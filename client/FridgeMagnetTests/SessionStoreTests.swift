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

    private func makeStore(transport: SessionStubTransport) -> (SessionStore, FakeAccountNotificationClearer) {
        let clearer = FakeAccountNotificationClearer()
        let client = APIClient(transport: transport, baseURL: URL(string: "http://test.local")!)
        return (SessionStore(apiClient: client, notificationClearer: clearer), clearer)
    }

    func testSignOutTellsServerWhichDeviceToTurnOffAndClearsLocalNotifications() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-1"))
        PushDeviceTokenStore.save("aabbccdd")
        let transport = SessionStubTransport()
        let (store, clearer) = makeStore(transport: transport)

        await store.signOut()

        let bodies = await transport.logoutBodies()
        XCTAssertEqual(bodies.count, 1)
        XCTAssertEqual(bodies.first?.refreshToken, "refresh-1")
        XCTAssertEqual(bodies.first?.apnsToken, "aabbccdd")
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(KeychainTokenStore.read())
        XCTAssertEqual(clearer.clearCount, 1)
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
}
