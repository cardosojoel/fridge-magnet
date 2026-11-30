import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Limpador falso — conta quantas vezes a sessão pediu para apagar as notificações locais.
/// Interno (não `private`): `HouseholdViewModelTests` e `PushRegistrationServiceTests` também
/// o injetam, para nenhum teste tocar no centro de notificações real.
@MainActor
final class FakeAccountNotificationClearer: AccountNotificationClearing {
    private(set) var clearCount = 0

    func clearAccountNotifications() async {
        clearCount += 1
    }
}

/// Push do aparelho falso — conta as saídas e as voltas de conta que a sessão pediu e anota
/// se a sessão ainda estava salva na hora da saída (prova que a saída vem antes do logout,
/// que apaga a sessão salva antes de ir para a rede).
@MainActor
final class FakeDevicePushSession: DevicePushSession {
    private let knownToken: String?
    private(set) var signOutCount = 0
    private(set) var resumeCount = 0
    private(set) var sessionWasSavedAtSignOut: [Bool] = []

    init(knownToken: String? = nil) {
        self.knownToken = knownToken
    }

    func signOutDevice() -> String? {
        signOutCount += 1
        sessionWasSavedAtSignOut.append(KeychainTokenStore.read() != nil)
        return knownToken
    }

    func resumeAfterSignIn() {
        resumeCount += 1
    }
}

/// Transporte deste arquivo: logout (204 ou sem rede) e a casa atual (200, 403 ou sem rede).
private actor SessionStubTransport: APIClientTransport {
    enum HouseholdReply: Sendable {
        case household
        case noHousehold
        case networkFailure
    }

    private let householdReply: HouseholdReply
    private let logoutFails: Bool
    private(set) var recordedRequests: [URLRequest] = []

    init(householdReply: HouseholdReply = .household, logoutFails: Bool = false) {
        self.householdReply = householdReply
        self.logoutFails = logoutFails
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        recordedRequests.append(request)
        let url = request.url!
        let path = url.path
        if path.hasSuffix("auth/logout") {
            if logoutFails { throw URLError(.notConnectedToInternet) }
            return (Data(), Self.response(url, 204))
        }
        if path.hasSuffix("households/current") {
            switch householdReply {
            case .household:
                let dto = HouseholdDTO(id: UUID(), name: "Casa Teste", memberCount: 2, myRole: .adulto)
                return (try ServerWire.encoder.encode(dto), Self.response(url, 200))
            case .noHousehold:
                return (Data(), Self.response(url, 403))
            case .networkFailure:
                throw URLError(.notConnectedToInternet)
            }
        }
        if path.hasSuffix("auth/session") {
            let session = SessionResponse(
                accessToken: "access", refreshToken: "refresh", expiresIn: 900, user: UserDTO(id: UUID())
            )
            return (try ServerWire.encoder.encode(session), Self.response(url, 200))
        }
        fatalError("rota não esperada no teste: \(path)")
    }

    func logoutBodies() -> [LogoutRequest] {
        recordedRequests
            .filter { ($0.url?.path ?? "").hasSuffix("auth/logout") }
            .compactMap(\.httpBody)
            .compactMap { try? JSONDecoder().decode(LogoutRequest.self, from: $0) }
    }

    private static func response(_ url: URL, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

/// Transporte que segura a resposta do primeiro logout até o teste liberar — a rede fraca, em
/// que o servidor demora a responder. Logouts seguintes respondem na hora, para um segundo
/// logout indevido aparecer na contagem em vez de travar o teste.
private actor HeldLogoutTransport: APIClientTransport {
    private(set) var logoutCount = 0
    private var heldLogout: CheckedContinuation<Void, Never>?
    private var releasedEarly = false
    private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        guard url.path.hasSuffix("auth/logout") else {
            fatalError("rota não esperada no teste: \(url.path)")
        }
        logoutCount += 1
        let response = HTTPURLResponse(url: url, statusCode: 204, httpVersion: nil, headerFields: nil)!
        guard logoutCount == 1 else { return (Data(), response) }
        arrivalWaiters.forEach { $0.resume() }
        arrivalWaiters = []
        if !releasedEarly {
            await withCheckedContinuation { heldLogout = $0 }
        }
        return (Data(), response)
    }

    /// Volta quando o primeiro logout chegou ao transporte (e está sendo segurado).
    func waitForLogout() async {
        guard logoutCount == 0 else { return }
        await withCheckedContinuation { arrivalWaiters.append($0) }
    }

    func releaseLogout() {
        if let heldLogout {
            heldLogout.resume()
            self.heldLogout = nil
        } else {
            releasedEarly = true
        }
    }
}

@MainActor
final class SessionStoreTests: XCTestCase {
    private let pushTokenKey = "com.fridgemagnet.push.lastKnownApnsTokenHex"

    // O app hospedeiro dos testes pode já ter guardado um token de push ou uma sessão naquele
    // Mac: cada teste começa sem os dois (`testSignOutWithoutKnownDeviceTokenSendsNone`
    // depende disso).
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
        UserDefaults.standard.removeObject(forKey: pushTokenKey)
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        UserDefaults.standard.removeObject(forKey: pushTokenKey)
        super.tearDown()
    }

    private func makeStore(
        transport: SessionStubTransport,
        devicePush: FakeDevicePushSession? = nil
    ) -> (SessionStore, FakeAccountNotificationClearer) {
        let clearer = FakeAccountNotificationClearer()
        let client = APIClient(transport: transport, baseURL: URL(string: "http://test.local")!)
        let store = SessionStore(
            apiClient: client,
            notificationClearer: clearer,
            devicePush: devicePush ?? FakeDevicePushSession()
        )
        return (store, clearer)
    }

    func testSignOutTellsServerWhichDeviceToTurnOffAndClearsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-1"))
        let transport = SessionStubTransport()
        let (store, clearer) = makeStore(transport: transport, devicePush: FakeDevicePushSession(knownToken: "aabbccdd"))

        await store.signOut()

        let bodies = await transport.logoutBodies()
        XCTAssertEqual(bodies.count, 1)
        XCTAssertEqual(bodies.first?.refreshToken, "refresh-1")
        XCTAssertEqual(bodies.first?.apnsToken, "aabbccdd")
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(KeychainTokenStore.read())
        XCTAssertEqual(clearer.clearCount, 1)
    }

    func testHouseholdEndedMovesToGateAndClearsNotificationsWithoutNetwork() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-7"))
        let transport = SessionStubTransport(householdReply: .networkFailure)
        let (store, clearer) = makeStore(transport: transport)

        await store.householdEnded(sessionMark: store.sessionMark)

        XCTAssertEqual(store.state, .needsHousehold)
        XCTAssertNil(store.household)
        XCTAssertEqual(clearer.clearCount, 1)
        let requests = await transport.recordedRequests
        XCTAssertTrue(requests.isEmpty, "o 204 já confirmou; nenhuma ida à rede, que pode estar fora")
    }

    func testHouseholdEndedAfterSignOutLeavesSessionAndNotificationsAlone() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-12"))
        let transport = SessionStubTransport()
        let (store, clearer) = makeStore(transport: transport)
        let markAtRequest = store.sessionMark

        await store.signOut()
        XCTAssertEqual(clearer.clearCount, 1)
        await store.householdEnded(sessionMark: markAtRequest)

        XCTAssertEqual(store.state, .signedOut, "o 204 atrasado não tira do login quem já saiu da conta")
        XCTAssertEqual(clearer.clearCount, 1, "nem refaz a limpeza de avisos")
    }

    func testHouseholdEndedFromEarlierSessionDoesNotTouchTheNewAccount() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-13"))
        let transport = SessionStubTransport()
        let (store, clearer) = makeStore(transport: transport)
        await store.refreshHouseholdState()
        XCTAssertEqual(store.state, .inHousehold)
        let markAtRequest = store.sessionMark

        // A sessão expira e outra conta entra no mesmo aparelho (a marca muda a cada fim de sessão).
        await store.handleSessionExpired()
        KeychainTokenStore.save(TokenPair(accessToken: "access-2", refreshToken: "refresh-14"))
        await store.refreshHouseholdState()
        XCTAssertEqual(store.state, .inHousehold)
        let clearsBefore = clearer.clearCount
        XCTAssertNotEqual(markAtRequest, store.sessionMark)

        await store.householdEnded(sessionMark: markAtRequest)

        XCTAssertEqual(store.state, .inHousehold)
        XCTAssertNotNil(store.household, "a casa da conta nova não é tirada por um 204 antigo")
        XCTAssertEqual(clearer.clearCount, clearsBefore)
    }

    func testSignOutWithoutKnownDeviceTokenSendsNone() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-2"))
        let transport = SessionStubTransport()
        let (store, _) = makeStore(transport: transport)

        await store.signOut()

        let bodies = await transport.logoutBodies()
        XCTAssertEqual(bodies.count, 1)
        XCTAssertNil(bodies.first?.apnsToken)
    }

    func testSignOutOfflineStillEndsSessionAndClearsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-3"))
        PushDeviceTokenStore.save("aabbccdd")
        let transport = SessionStubTransport(logoutFails: true)
        let (store, clearer) = makeStore(transport: transport)

        await store.signOut()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(KeychainTokenStore.read())
        XCTAssertEqual(clearer.clearCount, 1)
    }

    func testSignOutEndsLocalSessionBeforeServerAnswers() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-11"))
        let transport = HeldLogoutTransport()
        let device = FakeDevicePushSession(knownToken: "aabbccdd")
        let clearer = FakeAccountNotificationClearer()
        let client = APIClient(transport: transport, baseURL: URL(string: "http://test.local")!)
        let store = SessionStore(apiClient: client, notificationClearer: clearer, devicePush: device)

        let firstSignOut = Task { await store.signOut() }
        await transport.waitForLogout()

        XCTAssertEqual(store.state, .signedOut, "com o servidor demorando, a conta já saiu da tela")
        XCTAssertNil(KeychainTokenStore.read(), "com o servidor demorando, a sessão já não fica salva no aparelho")

        // Segundo toque em "Sair da conta" enquanto o primeiro logout espera a rede.
        await store.signOut()
        let logoutsAfterSecondTap = await transport.logoutCount
        XCTAssertEqual(logoutsAfterSecondTap, 1, "o segundo toque não manda outro logout, agora sem o aparelho")

        // Alguém entra de novo antes de o primeiro logout terminar: a sessão nova fica.
        KeychainTokenStore.save(TokenPair(accessToken: "access-new", refreshToken: "refresh-new"))
        await transport.releaseLogout()
        await firstSignOut.value

        XCTAssertEqual(
            KeychainTokenStore.read()?.refreshToken, "refresh-new",
            "a resposta atrasada do logout não apaga a sessão de quem entrou depois"
        )
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(clearer.clearCount, 2)
    }

    func testSessionExpiryClearsLocalNotifications() async {
        let (store, clearer) = makeStore(transport: SessionStubTransport())

        await store.handleSessionExpired()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(clearer.clearCount, 1)
    }

    func testServerConfirmingNoHouseholdClearsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-4"))
        let (store, clearer) = makeStore(transport: SessionStubTransport(householdReply: .noHousehold))

        await store.hydrate()

        XCTAssertEqual(store.state, .needsHousehold)
        XCTAssertEqual(clearer.clearCount, 1, "saiu ou foi removido: os lembretes da casa não tocam mais aqui")
    }

    func testNetworkFailureWhileConfirmingHouseholdKeepsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-5"))
        let (store, clearer) = makeStore(transport: SessionStubTransport(householdReply: .networkFailure))

        await store.hydrate()

        XCTAssertEqual(clearer.clearCount, 0, "sem rede não é prova de que a pessoa saiu da casa")
    }

    func testStayingInHouseholdKeepsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-6"))
        let (store, clearer) = makeStore(transport: SessionStubTransport(householdReply: .household))

        await store.hydrate()

        XCTAssertEqual(store.state, .inHousehold)
        XCTAssertEqual(clearer.clearCount, 0)
    }

    func testSignOutTurnsDevicePushOffBeforeTellingServer() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-7"))
        let device = FakeDevicePushSession(knownToken: "aabbccdd")
        let (store, _) = makeStore(transport: SessionStubTransport(), devicePush: device)

        await store.signOut()

        XCTAssertEqual(device.signOutCount, 1)
        XCTAssertEqual(
            device.sessionWasSavedAtSignOut, [true],
            "o aparelho sai do sistema de avisos antes do logout, com ou sem rede"
        )
    }

    func testOfflineSignOutStillTurnsDevicePushOff() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-8"))
        let device = FakeDevicePushSession(knownToken: "aabbccdd")
        let (store, _) = makeStore(transport: SessionStubTransport(logoutFails: true), devicePush: device)

        await store.signOut()

        XCTAssertEqual(device.signOutCount, 1, "sem rede o servidor não fica sabendo; o aparelho sai mesmo assim")
        XCTAssertEqual(store.state, .signedOut)
    }

    func testSessionExpiryTurnsDevicePushOff() async {
        let device = FakeDevicePushSession()
        let (store, _) = makeStore(transport: SessionStubTransport(), devicePush: device)

        await store.handleSessionExpired()

        XCTAssertEqual(device.signOutCount, 1, "sessão que acabou: o aparelho não recebe mais avisos dela")
    }

    func testServerConfirmingNoHouseholdKeepsDevicePushOn() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-9"))
        let device = FakeDevicePushSession()
        let (store, _) = makeStore(transport: SessionStubTransport(householdReply: .noHousehold), devicePush: device)

        await store.hydrate()

        XCTAssertEqual(store.state, .needsHousehold)
        XCTAssertEqual(device.signOutCount, 0, "quem saiu da casa continua logado e pode entrar em outra")
    }

    func testSignInResumesDevicePush() async throws {
        let device = FakeDevicePushSession()
        let (store, _) = makeStore(transport: SessionStubTransport(householdReply: .household), devicePush: device)

        try await store.signIn(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)

        XCTAssertEqual(store.state, .inHousehold)
        XCTAssertEqual(device.resumeCount, 1, "a conta que entra volta a poder registrar o aparelho")
        XCTAssertEqual(device.signOutCount, 0)
    }

    func testSignOutFromNoHouseholdGateEndsSession() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-10"))
        let device = FakeDevicePushSession()
        let transport = SessionStubTransport(householdReply: .noHousehold)
        let (store, clearer) = makeStore(transport: transport, devicePush: device)
        await store.hydrate()
        XCTAssertEqual(store.state, .needsHousehold)

        await store.signOut()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(KeychainTokenStore.read())
        let bodies = await transport.logoutBodies()
        XCTAssertEqual(bodies.count, 1, "o servidor fica sabendo do logout também de quem não tem casa")
        XCTAssertEqual(device.signOutCount, 1)
        XCTAssertEqual(clearer.clearCount, 2, "uma limpeza pela casa que não existe, outra pela saída")
    }
}
