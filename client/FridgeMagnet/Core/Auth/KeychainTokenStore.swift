import Foundation
import Security
import Synchronization

/// Par access+refresh gravado no Keychain como um único blob `Codable` (D-10). O par é
/// atômico: meio par gravado (ex.: só o access, sem o refresh) é pior que nenhum, porque
/// `APIClient` não teria como renovar uma sessão com access expirado e refresh ausente.
struct TokenPair: Codable, Sendable, Equatable {
    var accessToken: String
    var refreshToken: String
}

/// Encapsula `SecItemAdd`/`SecItemCopyMatching`/`SecItemDelete` para a única conta de sessão
/// do FridgeMagnet. D-10 exige o Keychain e proíbe qualquer outro mecanismo de preferências do app
/// para este dado — nenhum outro arquivo de `Core/Auth` grava sessão em outro lugar (gate por
/// grep no plano 01-05, que por isso não pode citar literalmente o nome do mecanismo proibido
/// neste diretório).
///
/// `enum` sem estado próprio: cada chamada consulta o Keychain diretamente. O app tem várias
/// instâncias de `APIClient` (cada tela cria a sua), todas sobre este mesmo item, e cada uma
/// roda no próprio ator, em paralelo. Por isso toda operação passa por uma única trava do
/// processo: ler, comparar e gravar (ou apagar) acontecem sem que outra instância grave no
/// meio. As operações condicionais existem para a renovação de sessão, que só pode gravar ou
/// apagar se a sessão guardada ainda for aquela com que ela começou.
enum KeychainTokenStore {
    private static let service = "com.fridgemagnet.session"
    private static let account = "session"
    /// Trava síncrona, sem nenhuma espera dentro: quem a segura nunca suspende, então nada
    /// de outro ator intercala entre a leitura e a gravação.
    private static let lock = Mutex(())

    private static func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    /// Grava o par de tokens, sobrescrevendo qualquer valor anterior. Sempre apaga antes de
    /// inserir — evita `errSecDuplicateItem` numa segunda gravação e garante que salvar duas
    /// vezes sobrescreve em vez de duplicar.
    static func save(_ pair: TokenPair) {
        lock.withLock { _ in unlockedSave(pair) }
    }

    /// Lê o par salvo, ou `nil` se nada foi gravado (ou se o valor gravado não decodifica
    /// mais como `TokenPair` — tratado como "sem sessão", nunca como crash).
    static func read() -> TokenPair? {
        lock.withLock { _ in unlockedRead() }
    }

    /// Apaga a sessão salva. Idempotente — apagar quando não há nada salvo não é erro.
    static func delete() {
        lock.withLock { _ in unlockedDelete() }
    }

    /// Lê e apaga a sessão numa única operação (sair da conta): uma renovação que grave no
    /// meio não sobra guardada, e o par devolvido é o último que estava salvo.
    static func take() -> TokenPair? {
        lock.withLock { _ in
            let pair = unlockedRead()
            if pair != nil { unlockedDelete() }
            return pair
        }
    }

    /// Grava `pair` só se a sessão guardada ainda tiver o refresh token `expected`. Devolve
    /// se gravou; `false` quer dizer que a sessão mudou ou sumiu e nada foi tocado.
    static func replace(ifRefreshTokenIs expected: String, with pair: TokenPair) -> Bool {
        lock.withLock { _ in
            guard unlockedRead()?.refreshToken == expected else { return false }
            unlockedSave(pair)
            return true
        }
    }

    /// Apaga a sessão só se ela ainda tiver o refresh token `expected`. Devolve se apagou.
    static func delete(ifRefreshTokenIs expected: String) -> Bool {
        lock.withLock { _ in
            guard unlockedRead()?.refreshToken == expected else { return false }
            unlockedDelete()
            return true
        }
    }

    // MARK: - Acesso direto ao Keychain, sempre com a trava já tomada

    private static func unlockedSave(_ pair: TokenPair) {
        guard let data = try? JSONEncoder().encode(pair) else { return }
        SecItemDelete(baseQuery() as CFDictionary)
        var attributes = baseQuery()
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(attributes as CFDictionary, nil)
    }

    private static func unlockedRead() -> TokenPair? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(TokenPair.self, from: data)
    }

    private static func unlockedDelete() {
        SecItemDelete(baseQuery() as CFDictionary)
    }
}
