import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Resposta de "qual é a minha casa" que chega depois de a pessoa sair, ou de sair e entrar
/// com outra conta: o resultado de uma sessão que já acabou não é aplicado. O transporte que
/// segura a resposta é o de `SessionRaceTests.swift`.
@MainActor
final class SessionStoreHouseholdRaceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        super.tearDown()
    }

    private func makeStore(transport: HeldResponseTransport) -> (SessionStore, FakeAccountNotificationClearer) {
        let clearer = FakeAccountNotificationClearer()
        let client = APIClient(transport: transport, baseURL: raceTestBaseURL)
        let store = SessionStore(apiClient: client, notificationClearer: clearer, devicePush: FakeDevicePushSession())
        return (store, clearer)
    }

    func testHouseholdAnswerArrivingAfterSignOutKeepsSignedOut() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-old", refreshToken: "refresh-old"))
        let transport = HeldResponseTransport(hold: [.household], acceptedAccessTokens: ["access-old"])
        let (store, _) = makeStore(transport: transport)

        let hydrating = Task { await store.hydrate() }
        await transport.waitUntilHeld(.household)
        await store.signOut()

        await transport.release(.household, with: .household("Casa Antiga"))
        await hydrating.value

        XCTAssertEqual(store.state, .signedOut, "a resposta atrasada não volta a mostrar a casa de quem saiu")
        XCTAssertNil(store.household)
    }

    func testNoHouseholdAnswerArrivingAfterSignOutKeepsSignedOut() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-old", refreshToken: "refresh-old"))
        let transport = HeldResponseTransport(hold: [.household], acceptedAccessTokens: ["access-old"])
        let (store, clearer) = makeStore(transport: transport)

        let refreshing = Task { await store.refreshHouseholdState() }
        await transport.waitUntilHeld(.household)
        await store.signOut()

        await transport.release(.household, with: .noHousehold)
        await refreshing.value

        XCTAssertEqual(store.state, .signedOut, "a resposta atrasada não leva quem saiu para a tela de criar casa")
        XCTAssertEqual(clearer.clearCount, 1, "só a limpeza da saída")
    }

    func testHouseholdAnswerOfPreviousAccountIsNotAppliedToNextAccount() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access-old", refreshToken: "refresh-old"))
        let transport = HeldResponseTransport(hold: [.household], acceptedAccessTokens: ["access-old"])
        let (store, clearer) = makeStore(transport: transport)

        let hydrating = Task { await store.hydrate() }
        await transport.waitUntilHeld(.household)
        await store.signOut()
        try await store.signIn(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)
        XCTAssertEqual(store.state, .inHousehold)
        XCTAssertEqual(store.household?.name, "Casa Nova")

        await transport.release(.household, with: .noHousehold)
        await hydrating.value

        XCTAssertEqual(store.state, .inHousehold, "a resposta da conta anterior não vale para a conta nova")
        XCTAssertEqual(store.household?.name, "Casa Nova")
        XCTAssertEqual(clearer.clearCount, 1, "os lembretes da conta nova não são apagados pela resposta antiga")
    }
}
