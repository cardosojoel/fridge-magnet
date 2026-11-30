import Foundation

/// Dono da renovação de 401 em voo e dos dois avisos de sessão do app no cliente (achado A3
/// do code review de 06/11/2026). A gravação do par no login (`APIClient.createSession`) e a
/// remoção ao sair da conta (`APIClient.beginLogout`) ficam fora daqui; a renovação só grava
/// ou apaga se a sessão guardada ainda for a que ela apresentou (`KeychainTokenStore`), então
/// uma renovação atrasada não desfaz um login nem uma saída.
///
/// Todo `APIClient()` do app usa `SessionCoordinator.shared`. As telas podem ter quantas
/// instâncias de `APIClient` quiserem: duas que recebem 401 ao mesmo tempo esperam a MESMA
/// renovação, porque um token de renovação vale uma vez só e o segundo uso encerraria a
/// sessão de quem não fez nada. Pelo mesmo motivo os avisos moram aqui: a renovação que
/// falha em qualquer tela leva o app ao login, e a que dá certo reenvia o aparelho.
///
/// Cada aviso tem um dono só (`SessionStore` para o de sessão encerrada,
/// `PushRegistrationService` para o de sessão estabelecida); registrar de novo substitui.
/// Nenhuma decisão de autorização é tomada aqui.
actor SessionCoordinator {
    static let shared = SessionCoordinator()

    /// Resposta do servidor ao pedido de renovação, já traduzida por `APIClient`.
    enum RefreshOutcome: Sendable {
        /// Par novo: vai para o Keychain e a requisição é repetida com ele.
        case renewed(TokenPair)
        /// A sessão acabou (token de renovação ausente, vencido ou revogado).
        case rejected
    }

    /// A renovação em voo e o número da sessão para a qual ela começou.
    private struct InFlightRefresh {
        let sessionNumber: UInt64
        let task: Task<TokenPair, Error>
    }

    private let loadSession: @Sendable () -> KeychainTokenStore.StoredSession
    private var refreshTask: InFlightRefresh?
    private var onSessionExpired: (@Sendable () async -> Void)?
    private var onSessionEstablished: (@Sendable () async -> Void)?
    /// Ligado enquanto o aviso de sessão estabelecida roda: outro aviso não começa por cima.
    private var isNotifyingEstablished = false

    /// `loadSession` só muda em teste, para simular o Keychain que não pode ser lido agora.
    init(loadSession: @escaping @Sendable () -> KeychainTokenStore.StoredSession = { KeychainTokenStore.load() }) {
        self.loadSession = loadSession
    }

    func setSessionExpiredHandler(_ handler: @escaping @Sendable () async -> Void) {
        onSessionExpired = handler
    }

    func setSessionEstablishedHandler(_ handler: @escaping @Sendable () async -> Void) {
        onSessionEstablished = handler
    }

    /// Chamado por `APIClient.createSession` depois de gravar o par do login.
    func sessionEstablished() async {
        await notifySessionEstablished()
    }

    /// Uma renovação por vez para o app inteiro: a primeira chamada cria a tarefa; as que
    /// chegam enquanto ela está em voo esperam o mesmo resultado. `request` faz só o pedido
    /// HTTP com o token de renovação guardado; `revokeDiscarded` pede ao servidor que revogue
    /// um par que o aparelho não vai guardar. Keychain e avisos ficam aqui.
    ///
    /// `sessionNumber` é o número da sessão guardada quando a requisição recusada saiu
    /// (`KeychainTokenStore.readWithSessionNumber()`). Se a sessão guardada passou a ser outra
    /// desde então (a pessoa saiu, ou saiu e entrou com outra conta), o 401 era da sessão
    /// anterior: renovar agora usaria a sessão nova e repetiria o pedido antigo como outra
    /// conta. A requisição termina como sessão encerrada, sem aviso e sem chamar o servidor; a
    /// sessão nova fica como está. Pelo mesmo motivo, só espera a renovação em voo quem saiu
    /// com a mesma sessão que ela.
    ///
    /// O aviso de sessão estabelecida roda DEPOIS de soltar a tarefa e só para quem a criou:
    /// o reenvio do aparelho faz uma requisição autenticada, e um 401 nela, com a tarefa ainda
    /// presa, esperaria a própria renovação para sempre, travando todas as telas.
    func refresh(
        forSession sessionNumber: UInt64,
        using request: @escaping @Sendable (_ refreshToken: String) async throws -> RefreshOutcome,
        revokeDiscarded: @escaping @Sendable (TokenPair) async -> Void
    ) async throws -> TokenPair {
        guard KeychainTokenStore.sessionNumber == sessionNumber else {
            throw APIClientError.sessionExpired
        }
        if let inFlight = refreshTask, inFlight.sessionNumber == sessionNumber {
            return try await inFlight.task.value
        }
        // Sem renovação em voo, ou a que está em voo é de uma sessão que já saiu (ela vai se
        // descartar sozinha): esta começa uma nova, com outro token de renovação.
        let task = Task { try await self.runRefresh(forSession: sessionNumber, request, revokeDiscarded) }
        refreshTask = InFlightRefresh(sessionNumber: sessionNumber, task: task)
        let pair: TokenPair
        do {
            pair = try await task.value
        } catch {
            release(task)
            throw error
        }
        release(task)
        await notifySessionEstablished()
        return pair
    }

    /// Solta a renovação em voo só se ainda for esta: uma renovação de sessão anterior que
    /// termina depois não solta a da sessão nova.
    private func release(_ task: Task<TokenPair, Error>) {
        if refreshTask?.task == task {
            refreshTask = nil
        }
    }

    /// Roda o aviso de sessão estabelecida numa tarefa própria e espera por ela.
    /// - Tarefa própria: não herda o cancelamento de quem pediu. A tela que disparou a
    ///   renovação pode sumir (o SwiftUI cancela o `.task` dela) e o reenvio do aparelho
    ///   continua.
    /// - Um por vez: uma renovação que termina enquanto o aviso roda (por exemplo, um 401
    ///   dentro do próprio reenvio do aparelho) não avisa de novo. Sem isso, um `/devices` que
    ///   responde 401 entraria em laço de renovações.
    private func notifySessionEstablished() async {
        guard !isNotifyingEstablished, let handler = onSessionEstablished else { return }
        isNotifyingEstablished = true
        let notify = Task { await handler() }
        await notify.value
        isNotifyingEstablished = false
    }

    private func runRefresh(
        forSession sessionNumber: UInt64,
        _ request: @Sendable (_ refreshToken: String) async throws -> RefreshOutcome,
        _ revokeDiscarded: @Sendable (TokenPair) async -> Void
    ) async throws -> TokenPair {
        let stored = loadSession()
        // A tarefa começa depois da conferência de `refresh`, e um login pode ter gravado no
        // meio. O número só cresce: igual agora, depois da leitura, quer dizer que a leitura
        // ainda era da sessão com que a requisição saiu.
        guard KeychainTokenStore.sessionNumber == sessionNumber else {
            throw APIClientError.sessionExpired
        }
        let current: TokenPair
        switch stored {
        case .found(let pair):
            current = pair
        case .absent:
            // Não havia sessão guardada nem quando a requisição saiu: o app vai para o login
            // mesmo assim. (Sessão apagada depois disso mudou o número e já parou acima.)
            await onSessionExpired?()
            throw APIClientError.sessionExpired
        case .unavailable:
            // O Keychain não pôde ser lido agora (por exemplo, o aparelho ainda não foi
            // desbloqueado desde que ligou). A sessão pode estar intacta: sem aviso, sem
            // apagar nada; a próxima requisição lê de novo.
            throw APIClientError.sessionUnavailable
        }
        // Enquanto a resposta vinha, a pessoa pode ter saído da conta ou entrado de novo. Por
        // isso a renovação só grava ou apaga se a sessão guardada ainda for a que ela
        // apresentou, numa comparação e gravação sem espera no meio (`KeychainTokenStore`).
        // Se mudou, a requisição que esperava termina como sessão encerrada, sem aviso, e a
        // sessão nova fica como está.
        switch try await request(current.refreshToken) {
        case .rejected:
            // A recusa de uma sessão que já saiu não derruba a que entrou depois.
            if KeychainTokenStore.delete(ifRefreshTokenIs: current.refreshToken) {
                await onSessionExpired?()
            }
            throw APIClientError.sessionExpired
        case .renewed(let pair):
            guard KeychainTokenStore.replace(ifRefreshTokenIs: current.refreshToken, with: pair) else {
                await revokeDiscarded(pair)
                throw APIClientError.sessionExpired
            }
            return pair
        }
    }
}
