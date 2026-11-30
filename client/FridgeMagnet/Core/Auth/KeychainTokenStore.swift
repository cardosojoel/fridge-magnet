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
///
/// A trava guarda também o número da sessão: ele muda quando a sessão guardada passa a ser
/// outra (`save` do login, `take` da saída, `delete` e o `delete(ifRefreshTokenIs:)` que
/// apagou) e não muda em `replace`, porque a renovação continua a mesma sessão. Com ele, uma
/// requisição que saiu com o token de acesso de uma conta sabe, quando volta com 401, se a
/// sessão guardada ainda é a dela (`readWithSessionNumber()`).
enum KeychainTokenStore {
    private static let service = "com.fridgemagnet.session"
    private static let account = "session"
    /// Trava síncrona, sem nenhuma espera dentro: quem a segura nunca suspende, então nada
    /// de outro ator intercala entre a leitura e a gravação. O valor guardado é o número da
    /// sessão; só cresce.
    private static let lock = Mutex<UInt64>(0)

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
        lock.withLock { sessionNumber in
            unlockedSave(pair)
            sessionNumber &+= 1
        }
    }

    /// O que a leitura da sessão achou. "Não há sessão" e "não deu para ler agora" são coisas
    /// diferentes: o item é `AfterFirstUnlock`, e antes do primeiro desbloqueio depois de
    /// ligar o aparelho a leitura falha com a sessão intacta.
    enum StoredSession: Sendable, Equatable {
        case found(TokenPair)
        /// Nada gravado, ou o valor gravado não decodifica mais como `TokenPair` (tratado como
        /// "sem sessão", nunca como crash).
        case absent
        /// O Keychain recusou a leitura agora (qualquer status além de sucesso e de item
        /// inexistente). A sessão pode estar guardada.
        case unavailable
    }

    static func load() -> StoredSession {
        lock.withLock { _ in unlockedLoad() }
    }

    /// Lê o par salvo, ou `nil` se não há sessão OU se o Keychain não pôde ser lido agora.
    /// Quem precisa separar os dois casos (a renovação, em `SessionCoordinator`) usa `load()`.
    static func read() -> TokenPair? {
        lock.withLock { _ in unlockedRead() }
    }

    /// O par salvo (como `read()`) e o número da sessão, lidos juntos. É o que uma requisição
    /// autenticada guarda ao sair.
    static func readWithSessionNumber() -> (pair: TokenPair?, sessionNumber: UInt64) {
        lock.withLock { sessionNumber in (unlockedRead(), sessionNumber) }
    }

    /// O número da sessão de agora. Igual ao que uma requisição guardou ao sair quer dizer que,
    /// desde então, a sessão guardada continuou a mesma (no máximo renovada).
    static var sessionNumber: UInt64 {
        lock.withLock { $0 }
    }

    /// Apaga a sessão salva. Idempotente — apagar quando não há nada salvo não é erro.
    static func delete() {
        lock.withLock { sessionNumber in
            unlockedDelete()
            sessionNumber &+= 1
        }
    }

    /// Lê e apaga a sessão numa única operação (sair da conta): uma renovação que grave no
    /// meio não sobra guardada, e o par devolvido é o último que estava salvo.
    static func take() -> TokenPair? {
        lock.withLock { sessionNumber in
            let pair = unlockedRead()
            if pair != nil { unlockedDelete() }
            sessionNumber &+= 1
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
        lock.withLock { sessionNumber in
            guard unlockedRead()?.refreshToken == expected else { return false }
            unlockedDelete()
            sessionNumber &+= 1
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

    private static func unlockedLoad() -> StoredSession {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let pair = try? JSONDecoder().decode(TokenPair.self, from: data) else {
                return .absent
            }
            return .found(pair)
        case errSecItemNotFound:
            return .absent
        default:
            return .unavailable
        }
    }

    /// `nil` também quando o Keychain não pôde ser lido agora: para as comparações das
    /// operações condicionais, isso conta como "a sessão mudou" (nada é gravado nem apagado).
    private static func unlockedRead() -> TokenPair? {
        if case .found(let pair) = unlockedLoad() { return pair }
        return nil
    }

    private static func unlockedDelete() {
        SecItemDelete(baseQuery() as CFDictionary)
    }
}
