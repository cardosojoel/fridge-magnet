import XCTest
import Synchronization
import FridgeMagnetShared
@testable import FridgeMagnet

/// Servidor falso com a regra real do token de renovação: cada um vale uma vez; reapresentar
/// um já trocado encerra a sessão inteira, e daí em diante nenhum token dela vale. O
/// `FakeTransport` de `APIClientRefreshTests` aceita o mesmo token de renovação quantas vezes
/// vier e por isso não enxerga o defeito de duas renovações em paralelo. Token de acesso já
/// emitido continua valendo até a sessão acabar, como o token de acesso do servidor, que só
/// vence pelo prazo.
///
/// `hold` segura a resposta da renovação: até N recusas de token de acesso vencido (as duas
/// telas já bateram no 401) ou até N pedidos de renovação (as duas renovações já chegaram).
/// `alwaysUnauthorizedPathSuffix` faz uma rota responder 401 mesmo com token válido (por
/// exemplo, o `/devices` do reenvio do aparelho), sem contar como recusa de token vencido.
private actor RotatingRefreshTransport: APIClientTransport {
    enum RefreshHold: Sendable {
        case immediately
        case untilStaleRejections(Int)
        case untilRefreshRequests(Int)
    }

    private var validRefreshToken: String
    private var acceptedAccessTokens: Set<String>
    private var generation = 0
    private let hold: RefreshHold
    private let alwaysUnauthorizedPathSuffix: String?
    private var heldRefreshes: [CheckedContinuation<Void, Never>] = []

    private(set) var refreshCallCount = 0
    private(set) var staleRejections = 0
    private(set) var sessionEnded = false

    init(
        validRefreshToken: String,
        acceptedAccessToken: String = "access-0",
        hold: RefreshHold = .immediately,
        alwaysUnauthorizedPathSuffix: String? = nil
    ) {
        self.validRefreshToken = validRefreshToken
        self.acceptedAccessTokens = [acceptedAccessToken]
        self.hold = hold
        self.alwaysUnauthorizedPathSuffix = alwaysUnauthorizedPathSuffix
    }

    /// A sessão acabou no servidor (por exemplo, revogada em outro lugar).
    func endSession() {
        sessionEnded = true
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!

        if url.path.hasSuffix("auth/refresh") {
            refreshCallCount += 1
            let presented = try JSONDecoder().decode(RefreshRequest.self, from: request.httpBody ?? Data()).refreshToken
            if holdIsReleased {
                releaseHeldRefreshes()
            } else {
                await withCheckedContinuation { heldRefreshes.append($0) }
            }
            guard !sessionEnded, presented == validRefreshToken else {
                // Token já trocado (ou sessão já encerrada): como o servidor, encerra tudo.
                sessionEnded = true
                return (Data(), Self.response(url, 401))
            }
            generation += 1
            validRefreshToken = "refresh-\(generation)"
            let newAccessToken = "access-\(generation)"
            acceptedAccessTokens.insert(newAccessToken)
            let session = SessionResponse(
                accessToken: newAccessToken,
                refreshToken: validRefreshToken,
                expiresIn: 900,
                user: UserDTO(id: UUID())
            )
            return (try ServerWire.encoder.encode(session), Self.response(url, 200))
        }

        if let suffix = alwaysUnauthorizedPathSuffix, url.path.hasSuffix(suffix) {
            return (Data(), Self.response(url, 401))
        }

        let bearer = request.value(forHTTPHeaderField: "Authorization")
        let presentedAccess = bearer.map { String($0.dropFirst("Bearer ".count)) }
        guard !sessionEnded, let presentedAccess, acceptedAccessTokens.contains(presentedAccess) else {
            staleRejections += 1
            if holdIsReleased { releaseHeldRefreshes() }
            return (Data(), Self.response(url, 401))
        }
        let household = HouseholdDTO(id: UUID(), name: "Casa Rotativa", memberCount: 2, myRole: .adulto)
        return (try ServerWire.encoder.encode(household), Self.response(url, 200))
    }

    private var holdIsReleased: Bool {
        switch hold {
        case .immediately: true
        case .untilStaleRejections(let count): staleRejections >= count
        case .untilRefreshRequests(let count): refreshCallCount >= count
        }
    }

    private func releaseHeldRefreshes() {
        let waiting = heldRefreshes
        heldRefreshes.removeAll()
        waiting.forEach { $0.resume() }
    }

    private static func response(_ url: URL, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

/// Leitura da sessão que o teste pode travar, como o Keychain antes do primeiro desbloqueio
/// do aparelho: travada, devolve `.unavailable`; destravada, lê o Keychain de verdade.
private final class LockableKeychain: Sendable {
    private let locked = Mutex(false)

    func lock() { locked.withLock { $0 = true } }

    func load() -> KeychainTokenStore.StoredSession {
        let isLocked = locked.withLock { $0 }
        return isLocked ? .unavailable : KeychainTokenStore.load()
    }
}

/// Contador seguro entre tarefas, para os avisos.
private actor CallCounter {
    private(set) var count = 0
    func increment() { count += 1 }
}

/// Achado A3 do code review de 06/11/2026: a renovação e os avisos de sessão valem para o app
/// inteiro, não para cada `APIClient`.
@MainActor
final class SessionCoordinatorTests: XCTestCase {
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        super.tearDown()
    }

    private func url() -> URL { URL(string: "http://test.local")! }

    /// Quase determinístico. A segunda recusa solta a renovação presa; daí em diante, a segunda
    /// tela chegar ao coordenador corre contra a renovação terminar (decodificar, gravar,
    /// limpar `refreshTask`). A segunda tela tem menos saltos entre actors e quase sempre
    /// ganha. Se a renovação ganhar, a segunda tela faz uma renovação legítima com
    /// `refresh-1`: `refreshCount` dá 2, `sessionEnded` continua `false` e o Keychain fica com
    /// `access-2`, sem defeito nenhum. Por isso: falha só em `refreshCount` (2) e no Keychain,
    /// com `sessionEnded` `false`, roda de novo uma vez; falha de novo, ou `sessionEnded`
    /// `true`, é defeito.
    func testTwoScreensWithExpiredAccessTokenShareOneRenewal() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0", hold: .untilStaleRejections(2))
        let session = SessionCoordinator()
        let feedScreen = APIClient(transport: transport, baseURL: url(), session: session)
        let householdScreen = APIClient(transport: transport, baseURL: url(), session: session)
        let ended = Flag()
        await feedScreen.setSessionExpiredHandler { await ended.set() }

        async let fromFeed = feedScreen.currentHousehold()
        async let fromHousehold = householdScreen.currentHousehold()
        let households = try await [fromFeed, fromHousehold]

        XCTAssertEqual(households.map { $0?.name }, ["Casa Rotativa", "Casa Rotativa"])
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 1, "duas telas com o token vencido fazem UMA renovação")
        let sessionEnded = await transport.sessionEnded
        XCTAssertFalse(sessionEnded, "o servidor nunca vê o mesmo token de renovação duas vezes")
        XCTAssertEqual(KeychainTokenStore.read(), TokenPair(accessToken: "access-1", refreshToken: "refresh-1"))
        let endedFlag = await ended.value
        XCTAssertFalse(endedFlag, "ninguém foi mandado para o login")
    }

    /// Controle: o defeito do achado A3 (cada tela com a própria renovação). Prova que o
    /// servidor falso enxerga o reuso; nenhum código do app monta `APIClient` assim.
    func testScreensWithSeparateCoordinatorsRenewTwiceAndTheServerEndsTheSession() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0", hold: .untilRefreshRequests(2))
        let feedScreen = APIClient(transport: transport, baseURL: url(), session: SessionCoordinator())
        let householdScreen = APIClient(transport: transport, baseURL: url(), session: SessionCoordinator())

        async let fromFeed = try? feedScreen.currentHousehold()
        async let fromHousehold = try? householdScreen.currentHousehold()
        _ = await (fromFeed, fromHousehold)

        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 2)
        let sessionEnded = await transport.sessionEnded
        XCTAssertTrue(sessionEnded, "o segundo uso do mesmo token de renovação encerra a sessão")
    }

    func testRejectedRenewalOnAnyScreenReachesTheOneSessionEndedHandler() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-ja-trocado"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let sessionOwner = APIClient(transport: transport, baseURL: url(), session: session)
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        let ended = Flag()
        await sessionOwner.setSessionExpiredHandler { await ended.set() }

        do {
            _ = try await screen.currentHousehold()
            XCTFail("esperava sessionExpired")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        XCTAssertNil(KeychainTokenStore.read(), "sessão recusada sai do Keychain")
        let endedFlag = await ended.value
        XCTAssertTrue(endedFlag, "a renovação recusada numa tela qualquer avisa quem leva ao login")
    }

    func testRenewalWithoutStoredSessionSignalsSessionEndedWithoutCallingServer() async {
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let client = APIClient(transport: transport, baseURL: url(), session: SessionCoordinator())
        let ended = Flag()
        await client.setSessionExpiredHandler { await ended.set() }

        do {
            _ = try await client.currentHousehold()
            XCTFail("esperava sessionExpired")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0, "sem sessão guardada não há o que renovar")
        let endedFlag = await ended.value
        XCTAssertTrue(endedFlag, "sessão já apagada também leva ao login")
    }

    func testRenewalOnAnyScreenReachesTheOneSessionEstablishedHandler() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let pushOwner = APIClient(transport: transport, baseURL: url(), session: session)
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        let established = Flag()
        await pushOwner.setSessionEstablishedHandler { await established.set() }

        _ = try await screen.currentHousehold()

        let establishedFlag = await established.value
        XCTAssertTrue(establishedFlag, "toda renovação, de qualquer tela, reenvia o aparelho (F1-04)")
    }

    /// O SwiftUI cancela o `.task` da tela que some. O reenvio do aparelho disparado pela
    /// renovação dessa tela não pode herdar o cancelamento: com ele, `URLSession` falha na
    /// hora e a espera entre tentativas volta na hora, e o reenvio se perde.
    func testCancelledScreenDoesNotCancelTheDeviceResend() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let pushOwner = APIClient(transport: transport, baseURL: url(), session: session)
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        let ran = Flag()
        let ranCancelled = Flag()
        await pushOwner.setSessionEstablishedHandler {
            await ran.set()
            if Task.isCancelled { await ranCancelled.set() }
        }

        // A tarefa da tela nasce no actor principal e só começa quando o teste suspende:
        // o cancelamento já está marcado quando a renovação e o aviso rodam.
        let screenTask = Task { try await screen.currentHousehold() }
        screenTask.cancel()
        _ = try? await screenTask.value

        let ranFlag = await ran.value
        XCTAssertTrue(ranFlag, "a renovação de uma tela cancelada ainda reenvia o aparelho")
        let ranCancelledFlag = await ranCancelled.value
        XCTAssertFalse(ranCancelledFlag, "o reenvio roda numa tarefa própria, sem o cancelamento da tela")
    }

    /// `/devices` responde 401 mesmo com o token recém-renovado. A renovação de dentro do
    /// reenvio não pode esperar a própria renovação (travaria todas as telas) nem avisar de
    /// novo (laço de renovações). Na ordem `aviso` antes de `refreshTask = nil`, ou sem a
    /// trava de reentrada, este teste estoura o tempo limite.
    func testRenewalInsideTheDeviceResendNeitherHangsNorLoops() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0", alwaysUnauthorizedPathSuffix: "devices")
        let session = SessionCoordinator()
        let pushOwner = APIClient(transport: transport, baseURL: url(), session: session)
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        let resends = CallCounter()
        await pushOwner.setSessionEstablishedHandler {
            await resends.increment()
            _ = try? await pushOwner.send(path: "api/v1/devices", method: "POST", body: nil, requiresAuth: true)
        }

        let finished = expectation(description: "a tela recebe a resposta")
        let screenTask = Task {
            let name = try? await screen.currentHousehold()?.name
            finished.fulfill()
            return name
        }
        await fulfillment(of: [finished], timeout: 5)

        let householdName = await screenTask.value
        XCTAssertEqual(householdName, "Casa Rotativa", "o token de acesso da primeira renovação ainda vale")
        let resendCount = await resends.count
        XCTAssertEqual(resendCount, 1, "a renovação de dentro do reenvio não reenvia de novo")
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 2, "a da tela e uma de dentro do reenvio; a retentativa única de send limita o resto")
        let sessionEnded = await transport.sessionEnded
        XCTAssertFalse(sessionEnded)
    }

    /// Keychain ilegível agora (aparelho ainda não desbloqueado desde que ligou) não é sessão
    /// encerrada: sem aviso, sem apagar nada e sem chamar o servidor.
    func testUnreadableKeychainFailsTheRequestWithoutEndingTheSession() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"))
        let keychain = LockableKeychain()
        keychain.lock()
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator(loadSession: { keychain.load() })
        let client = APIClient(transport: transport, baseURL: url(), session: session)
        let ended = Flag()
        await client.setSessionExpiredHandler { await ended.set() }

        do {
            _ = try await client.currentHousehold()
            XCTFail("esperava sessionUnavailable")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionUnavailable)
        }

        let endedFlag = await ended.value
        XCTAssertFalse(endedFlag, "Keychain travado não leva ao login")
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0)
        XCTAssertEqual(
            KeychainTokenStore.read(),
            TokenPair(accessToken: "stale-access", refreshToken: "refresh-0"),
            "a sessão guardada fica intacta"
        )
    }

    /// A conferência de dentro da renovação: o 401 é da conta X e a sessão guardada passa a
    /// ser a de Y entre a conferência de `refresh` e a leitura do Keychain (a leitura injetada
    /// grava Y antes de ler, no ponto exato da corrida). Sem a conferência depois da leitura,
    /// a renovação usaria o token de renovação de Y e repetiria o pedido de X como Y.
    func testSessionReplacedBetweenTheCheckAndTheKeychainReadIsNotRenewed() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-x", refreshToken: "refresh-x"))
        let accountY = TokenPair(accessToken: "access-y", refreshToken: "refresh-y")
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-y")
        let session = SessionCoordinator(loadSession: {
            KeychainTokenStore.save(accountY)
            return KeychainTokenStore.load()
        })
        let client = APIClient(transport: transport, baseURL: url(), session: session)
        let ended = Flag()
        let established = CallCounter()
        await client.setSessionExpiredHandler { await ended.set() }
        await client.setSessionEstablishedHandler { await established.increment() }

        do {
            _ = try await client.currentHousehold()
            XCTFail("o pedido da conta X deveria terminar como sessão encerrada")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0, "o token de renovação de Y não é usado pelo pedido de X")
        XCTAssertEqual(KeychainTokenStore.read(), accountY, "a sessão de Y fica intacta")
        let endedFlag = await ended.value
        XCTAssertFalse(endedFlag, "nenhum aviso de sessão encerrada: Y continua dentro")
        let establishedCount = await established.count
        XCTAssertEqual(establishedCount, 0, "nenhuma renovação, nenhum reenvio do aparelho")
    }

    func testAppClientsShareOneCoordinatorAndInjectedClientsDoNot() {
        XCTAssertTrue(APIClient().session === SessionCoordinator.shared, "todo APIClient() do app usa o coordenador do app")
        XCTAssertTrue(APIClient().session === APIClient().session)
        let injected = APIClient(transport: RotatingRefreshTransport(validRefreshToken: "x"), baseURL: url())
        XCTAssertFalse(
            injected.session === SessionCoordinator.shared,
            "teste nunca renova nem avisa pelo coordenador do app hospedeiro"
        )
    }

    /// Pergunta aberta 2, a parte que faltava: a requisição saiu com o token de acesso da
    /// conta X e ficou presa na rede; a pessoa saiu e entrou como Y; só então chega o 401 da
    /// requisição antiga. Renovar ali usaria a sessão guardada, que já é a de Y, e repetiria o
    /// pedido de X como Y. Esperado: nenhuma renovação, nenhuma repetição, nenhum aviso, a
    /// sessão de Y intacta e Y continua dentro.
    func testRequestOfPreviousAccountAnswered401AfterNewSignInIsNotRetriedAsTheNewAccount() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access-x", refreshToken: "refresh-x"))
        let accountY = TokenPair(accessToken: "access-y", refreshToken: "refresh-y")
        let transport = HeldResponseTransport(hold: [.household], loginPair: accountY)
        let session = SessionCoordinator()
        let screen = APIClient(transport: transport, baseURL: raceTestBaseURL, session: session)
        let sessionClient = APIClient(transport: transport, baseURL: raceTestBaseURL, session: session)
        let ended = Flag()
        let established = CallCounter()
        await sessionClient.setSessionExpiredHandler { await ended.set() }
        await sessionClient.setSessionEstablishedHandler { await established.increment() }

        let oldRequest = Task { try await screen.currentHousehold() }
        await transport.waitUntilHeld(.household)
        await sessionClient.beginLogout(apnsToken: nil)?.value
        _ = try await sessionClient.createSession(provider: .apple, identityToken: "tok-y", displayName: nil, gender: nil)
        XCTAssertEqual(KeychainTokenStore.read(), accountY)

        await transport.release(.household, with: .refused)

        do {
            _ = try await oldRequest.value
            XCTFail("a requisição da conta anterior deveria terminar como sessão encerrada")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }
        let refreshTokensSent = await transport.refreshRequestTokens()
        XCTAssertEqual(refreshTokensSent, [], "nenhuma renovação: o 401 era da sessão de X")
        let bearers = await transport.householdBearers()
        XCTAssertEqual(bearers, ["Bearer access-x"], "o pedido de X não é repetido com o token de Y")
        XCTAssertEqual(KeychainTokenStore.read(), accountY, "a sessão de Y fica intacta no Keychain")
        let endedFlag = await ended.value
        XCTAssertFalse(endedFlag, "nenhum aviso de sessão encerrada: Y continua dentro")
        let establishedCount = await established.count
        XCTAssertEqual(establishedCount, 1, "só o login de Y conta como sessão estabelecida")

        let householdOfY = try await screen.currentHousehold()
        XCTAssertEqual(householdOfY?.name, "Casa Nova", "a próxima requisição sai e volta como Y")
    }
}

/// O número de sessão do Keychain: muda quando a sessão guardada passa a ser outra (login,
/// saída, apagada), nunca na renovação, que continua a mesma sessão.
final class KeychainSessionNumberTests: XCTestCase {
    override func tearDown() {
        KeychainTokenStore.delete()
        super.tearDown()
    }

    func testSessionNumberChangesWhenTheSavedSessionChangesButNotOnRenewal() {
        let first = TokenPair(accessToken: "a1", refreshToken: "r1")
        KeychainTokenStore.save(first)
        let afterLogin = KeychainTokenStore.readWithSessionNumber()
        XCTAssertEqual(afterLogin.pair, first, "o par e o número saem da mesma leitura")

        XCTAssertTrue(KeychainTokenStore.replace(ifRefreshTokenIs: "r1", with: TokenPair(accessToken: "a2", refreshToken: "r2")))
        XCTAssertEqual(KeychainTokenStore.readWithSessionNumber().sessionNumber, afterLogin.sessionNumber, "renovação é a mesma sessão")
        XCTAssertFalse(KeychainTokenStore.delete(ifRefreshTokenIs: "outro"))
        XCTAssertEqual(KeychainTokenStore.readWithSessionNumber().sessionNumber, afterLogin.sessionNumber, "nada apagado, nada muda")

        var last = afterLogin.sessionNumber
        func assertChanged(_ what: String, file: StaticString = #filePath, line: UInt = #line) {
            let now = KeychainTokenStore.readWithSessionNumber().sessionNumber
            XCTAssertNotEqual(now, last, what, file: file, line: line)
            last = now
        }
        KeychainTokenStore.save(TokenPair(accessToken: "a3", refreshToken: "r3"))
        assertChanged("login novo")
        _ = KeychainTokenStore.take()
        assertChanged("saída da conta")
        KeychainTokenStore.save(first)
        assertChanged("login novo")
        XCTAssertTrue(KeychainTokenStore.delete(ifRefreshTokenIs: "r1"))
        assertChanged("sessão recusada apagada")
        KeychainTokenStore.save(first)
        assertChanged("login novo")
        KeychainTokenStore.delete()
        assertChanged("sessão apagada")
    }
}

/// A3 de ponta a ponta: a sessão encerrada em qualquer tela leva o app ao login, uma vez.
@MainActor
final class SessionStoreSharedSessionTests: XCTestCase {
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        super.tearDown()
    }

    private func url() -> URL { URL(string: "http://test.local")! }

    /// Toda sessão de teste recebe os falsos de limpeza e de push do aparelho: nenhum teste
    /// toca o centro de notificações nem o registro de avisos de verdade.
    private func makeStore(
        transport: RotatingRefreshTransport,
        session: SessionCoordinator
    ) -> (SessionStore, FakeAccountNotificationClearer, FakeDevicePushSession) {
        let clearer = FakeAccountNotificationClearer()
        let device = FakeDevicePushSession()
        let client = APIClient(transport: transport, baseURL: url(), session: session)
        let store = SessionStore(apiClient: client, notificationClearer: clearer, devicePush: device)
        return (store, clearer, device)
    }

    func testSessionStoreThatNeverHydratesDoesNotTakeOverTheSessionHandler() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let (kept, keptClearer, keptDevice) = makeStore(transport: transport, session: session)
        await kept.hydrate()
        XCTAssertEqual(kept.state, .inHousehold)

        // Como o SwiftUI ao reconstruir a raiz: nasce outra instância, que nunca hidrata.
        let (discarded, discardedClearer, discardedDevice) = makeStore(transport: transport, session: session)
        await transport.endSession()
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        _ = try? await screen.currentHousehold()

        XCTAssertEqual(kept.state, .signedOut, "a instância que o app usa recebe o fim da sessão")
        XCTAssertEqual(keptClearer.clearCount, 1)
        XCTAssertEqual(keptDevice.signOutCount, 1)
        XCTAssertEqual(discarded.state, .loading, "a instância descartada não rouba o aviso")
        XCTAssertEqual(discardedClearer.clearCount, 0)
        XCTAssertEqual(discardedDevice.signOutCount, 0)
    }

    func testSessionEndedOnAnotherScreenTakesTheAppToLogin() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let (store, clearer, device) = makeStore(transport: transport, session: session)
        await store.hydrate()
        XCTAssertEqual(store.state, .inHousehold)

        await transport.endSession()
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        do {
            _ = try await screen.currentHousehold()
            XCTFail("esperava sessionExpired")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        XCTAssertEqual(store.state, .signedOut, "a sessão encerrada numa tela leva o app ao login")
        XCTAssertEqual(clearer.clearCount, 1)
        XCTAssertEqual(device.signOutCount, 1, "o aparelho sai do sistema de avisos uma vez")
    }

    /// `JoinByCodeView` e `OnboardingView` chamam `hydrate()` de novo na mesma instância: o
    /// registro do aviso substitui o anterior, e o fim da sessão continua chegando uma vez só.
    func testHydratingTwiceStillEndsTheSessionOnce() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let (store, clearer, device) = makeStore(transport: transport, session: session)
        await store.hydrate()
        await store.hydrate()
        XCTAssertEqual(store.state, .inHousehold)

        await transport.endSession()
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        _ = try? await screen.currentHousehold()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(clearer.clearCount, 1, "hidratar duas vezes não registra dois avisos")
        XCTAssertEqual(device.signOutCount, 1)
    }

    func testHydrateWithEndedSessionSignsOutAndClearsOnce() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-ja-trocado"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let (store, clearer, device) = makeStore(transport: transport, session: SessionCoordinator())

        await store.hydrate()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(clearer.clearCount, 1, "o aviso e o tratamento do erro não limpam duas vezes")
        XCTAssertEqual(device.signOutCount, 1, "o aviso e o tratamento do erro não desregistram duas vezes")
        XCTAssertNil(KeychainTokenStore.read())
    }

    func testSessionEndingWithoutRegisteredHandlerStillGoesToLogin() async {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "refresh-ja-trocado"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let (store, clearer, device) = makeStore(transport: transport, session: SessionCoordinator())

        // Sem `hydrate()`: ninguém registrou o aviso neste coordenador.
        await store.refreshHouseholdState()

        XCTAssertEqual(store.state, .signedOut, "sessão encerrada nunca deixa o app parado")
        XCTAssertEqual(clearer.clearCount, 1)
        XCTAssertEqual(device.signOutCount, 1)
    }

    /// Sessão já apagada (por exemplo, pela saída da conta) com uma tela ainda pedindo dados:
    /// o app vai para o login sem chamar o servidor.
    func testSessionAlreadyGoneOnAnotherScreenTakesTheAppToLoginWithoutCallingServer() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let session = SessionCoordinator()
        let (store, clearer, device) = makeStore(transport: transport, session: session)
        await store.hydrate()
        XCTAssertEqual(store.state, .inHousehold)

        KeychainTokenStore.delete()
        let screen = APIClient(transport: transport, baseURL: url(), session: session)
        do {
            _ = try await screen.currentHousehold()
            XCTFail("esperava sessionExpired")
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired)
        }

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(clearer.clearCount, 1)
        XCTAssertEqual(device.signOutCount, 1)
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0, "sem sessão guardada não há o que renovar")
    }

    /// Keychain ilegível agora não é sessão encerrada: o app continua onde está, sem limpar
    /// lembretes nem desregistrar o aparelho.
    func testUnreadableKeychainKeepsTheAppSignedIn() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-0", refreshToken: "refresh-0"))
        let transport = RotatingRefreshTransport(validRefreshToken: "refresh-0")
        let keychain = LockableKeychain()
        let (store, clearer, device) = makeStore(
            transport: transport,
            session: SessionCoordinator(loadSession: { keychain.load() })
        )
        await store.hydrate()
        XCTAssertEqual(store.state, .inHousehold)

        // Daqui em diante o servidor recusa o token de acesso e o Keychain não pode ser lido.
        keychain.lock()
        await transport.endSession()
        await store.refreshHouseholdState()

        XCTAssertEqual(store.state, .inHousehold, "nada prova que a sessão ou a casa mudou")
        XCTAssertEqual(clearer.clearCount, 0)
        XCTAssertEqual(device.signOutCount, 0)
        let refreshCount = await transport.refreshCallCount
        XCTAssertEqual(refreshCount, 0)
        XCTAssertNotNil(KeychainTokenStore.read(), "a sessão guardada fica intacta")
    }
}
