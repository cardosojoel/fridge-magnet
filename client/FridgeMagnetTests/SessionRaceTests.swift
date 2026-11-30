import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Transporte que segura a primeira chamada de cada rota marcada até o teste responder por
/// ela: é a rede fraca, em que a resposta chega depois de a pessoa já ter saído ou entrado de
/// novo. As outras chamadas respondem na hora, como um servidor: a casa só aceita um access
/// token que ele mesmo emitiu, o logout responde 204 e o login devolve o par configurado.
/// Interno (não `private`): `SessionStoreHouseholdRaceTests` também o usa.
actor HeldResponseTransport: APIClientTransport {
    enum Route: String, CaseIterable, Sendable {
        case refresh = "auth/refresh"
        case household = "households/current"
        case logout = "auth/logout"
        case session = "auth/session"
    }

    enum Reply: Sendable {
        /// 200 da renovação com este par.
        case renewed(TokenPair)
        /// 401 da renovação: sessão recusada.
        case refused
        /// 200 da casa atual com este nome.
        case household(String)
        /// 403 da casa atual: sem casa.
        case noHousehold
    }

    private var routesToHold: Set<Route>
    private var held: [Route: CheckedContinuation<Reply, Never>] = [:]
    private var arrivalWaiters: [Route: [CheckedContinuation<Void, Never>]] = [:]
    private var logoutWaiters: [(refreshToken: String, continuation: CheckedContinuation<Void, Never>)] = []
    private var acceptedAccessTokens: Set<String>
    private let loginPair: TokenPair
    private let householdName: String
    private(set) var recordedRequests: [URLRequest] = []

    init(
        hold: Set<Route>,
        acceptedAccessTokens: Set<String> = [],
        loginPair: TokenPair = TokenPair(accessToken: "access-new-login", refreshToken: "refresh-new-login"),
        householdName: String = "Casa Nova"
    ) {
        self.routesToHold = hold
        self.acceptedAccessTokens = acceptedAccessTokens
        self.loginPair = loginPair
        self.householdName = householdName
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        recordedRequests.append(request)
        let url = request.url!
        guard let route = Route.allCases.first(where: { url.path.hasSuffix($0.rawValue) }) else {
            fatalError("rota não esperada no teste: \(url.path)")
        }
        if route == .logout, let token = Self.logoutRefreshToken(of: request) {
            let (matching, others) = (
                logoutWaiters.filter { $0.refreshToken == token },
                logoutWaiters.filter { $0.refreshToken != token }
            )
            logoutWaiters = others
            matching.forEach { $0.continuation.resume() }
        }
        if routesToHold.remove(route) != nil {
            arrivalWaiters.removeValue(forKey: route)?.forEach { $0.resume() }
            let reply = await withCheckedContinuation { held[route] = $0 }
            return respond(reply, url)
        }
        switch route {
        case .refresh:
            return respond(.refused, url)
        case .household:
            let bearer = request.value(forHTTPHeaderField: "Authorization") ?? ""
            let accepted = acceptedAccessTokens.contains { bearer == "Bearer \($0)" }
            return accepted ? respond(.household(householdName), url) : (Data(), Self.response(url, 401))
        case .logout:
            return (Data(), Self.response(url, 204))
        case .session:
            acceptedAccessTokens.insert(loginPair.accessToken)
            return Self.session(loginPair, url)
        }
    }

    /// Volta quando a primeira chamada da rota chegou e está sendo segurada.
    func waitUntilHeld(_ route: Route) async {
        guard held[route] == nil else { return }
        await withCheckedContinuation { arrivalWaiters[route, default: []].append($0) }
    }

    func release(_ route: Route, with reply: Reply) {
        guard let continuation = held.removeValue(forKey: route) else {
            fatalError("nenhuma chamada segurada em \(route.rawValue)")
        }
        continuation.resume(returning: reply)
    }

    /// Volta quando chega um logout que leva este refresh token.
    func waitForLogout(of refreshToken: String) async {
        guard !logoutRefreshTokens().contains(refreshToken) else { return }
        await withCheckedContinuation { logoutWaiters.append((refreshToken, $0)) }
    }

    func logoutRefreshTokens() -> [String] {
        recordedRequests.compactMap(Self.logoutRefreshToken(of:))
    }

    func refreshRequestTokens() -> [String] {
        recordedRequests
            .filter { ($0.url?.path ?? "").hasSuffix(Route.refresh.rawValue) }
            .compactMap(\.httpBody)
            .compactMap { try? JSONDecoder().decode(RefreshRequest.self, from: $0).refreshToken }
    }

    func householdBearers() -> [String?] {
        recordedRequests
            .filter { ($0.url?.path ?? "").hasSuffix(Route.household.rawValue) }
            .map { $0.value(forHTTPHeaderField: "Authorization") }
    }

    private func respond(_ reply: Reply, _ url: URL) -> (Data, HTTPURLResponse) {
        switch reply {
        case .renewed(let pair):
            acceptedAccessTokens.insert(pair.accessToken)
            return Self.session(pair, url)
        case .refused:
            return (Data(), Self.response(url, 401))
        case .household(let name):
            let dto = HouseholdDTO(id: UUID(), name: name, memberCount: 2, myRole: .adulto)
            return (try! ServerWire.encoder.encode(dto), Self.response(url, 200))
        case .noHousehold:
            return (Data(), Self.response(url, 403))
        }
    }

    private static func logoutRefreshToken(of request: URLRequest) -> String? {
        guard (request.url?.path ?? "").hasSuffix(Route.logout.rawValue), let body = request.httpBody else { return nil }
        return try? JSONDecoder().decode(LogoutRequest.self, from: body).refreshToken
    }

    private static func session(_ pair: TokenPair, _ url: URL) -> (Data, HTTPURLResponse) {
        let session = SessionResponse(
            accessToken: pair.accessToken, refreshToken: pair.refreshToken, expiresIn: 900, user: UserDTO(id: UUID())
        )
        return (try! ServerWire.encoder.encode(session), response(url, 200))
    }

    private static func response(_ url: URL, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

let raceTestBaseURL = URL(string: "http://test.local")!
private let newLoginPair = TokenPair(accessToken: "access-new-login", refreshToken: "refresh-new-login")

/// Renovação de sessão que responde depois de a sessão guardada ter mudado. O app tem várias
/// instâncias de `APIClient` (cada tela cria a sua) sobre a mesma sessão guardada, então a
/// renovação fica numa instância e o logout ou o login em outra.
final class APIClientSessionRaceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        super.tearDown()
    }

    func testRenewalAnsweredAfterSignOutOnAnotherClientLeavesNoSessionAndRevokesNewPair() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access-old", refreshToken: "refresh-old"))
        let transport = HeldResponseTransport(hold: [.refresh])
        let screen = APIClient(transport: transport, baseURL: raceTestBaseURL)
        let sessionClient = APIClient(transport: transport, baseURL: raceTestBaseURL)
        let established = Flag()
        await screen.setSessionEstablishedHandler { await established.set() }

        let call = Task { try await screen.currentHousehold() }
        await transport.waitUntilHeld(.refresh)
        await sessionClient.beginLogout(apnsToken: nil)?.value
        XCTAssertNil(KeychainTokenStore.read())

        await transport.release(.refresh, with: .renewed(TokenPair(accessToken: "access-late", refreshToken: "refresh-late")))

        await assertEndsAsSessionExpired(call)
        XCTAssertNil(KeychainTokenStore.read(), "a renovação atrasada não grava a sessão de quem já saiu")
        await assertLogoutArrives(of: "refresh-late", on: transport)
        let didEstablish = await established.value
        XCTAssertFalse(didEstablish, "o par descartado não conta como sessão nova")
    }

    func testRenewalAcceptedAfterNewSignInKeepsNewSessionAndRevokesDiscardedPair() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access-old", refreshToken: "refresh-old"))
        let transport = HeldResponseTransport(hold: [.refresh])
        let screen = APIClient(transport: transport, baseURL: raceTestBaseURL)
        let sessionClient = APIClient(transport: transport, baseURL: raceTestBaseURL)

        let call = Task { try await screen.currentHousehold() }
        await transport.waitUntilHeld(.refresh)
        _ = try await sessionClient.createSession(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)
        XCTAssertEqual(KeychainTokenStore.read(), newLoginPair)

        await transport.release(.refresh, with: .renewed(TokenPair(accessToken: "access-late", refreshToken: "refresh-late")))

        await assertEndsAsSessionExpired(call)
        XCTAssertEqual(KeychainTokenStore.read(), newLoginPair, "a renovação antiga não sobrescreve o login novo")
        await assertLogoutArrives(of: "refresh-late", on: transport)
        let revoked = await transport.logoutRefreshTokens()
        XCTAssertFalse(revoked.contains(newLoginPair.refreshToken), "a sessão do login novo não é revogada")
    }

    func testRenewalRefusedAfterNewSignInNeitherDeletesNorEndsNewSession() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access-old", refreshToken: "refresh-old"))
        let transport = HeldResponseTransport(hold: [.refresh])
        let screen = APIClient(transport: transport, baseURL: raceTestBaseURL)
        let sessionClient = APIClient(transport: transport, baseURL: raceTestBaseURL)
        let expired = Flag()
        await screen.setSessionExpiredHandler { await expired.set() }

        let call = Task { try await screen.currentHousehold() }
        await transport.waitUntilHeld(.refresh)
        _ = try await sessionClient.createSession(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)

        await transport.release(.refresh, with: .refused)

        await assertEndsAsSessionExpired(call)
        XCTAssertEqual(KeychainTokenStore.read(), newLoginPair, "a recusa da sessão antiga não apaga o login novo")
        let didExpire = await expired.value
        XCTAssertFalse(didExpire, "a recusa da sessão antiga não manda o app para a tela de entrar")
    }

    func testRenewalWithUnchangedSessionSavesNewPairAndRetries() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access-old", refreshToken: "refresh-old"))
        let transport = HeldResponseTransport(hold: [.refresh], householdName: "Casa Teste")
        let screen = APIClient(transport: transport, baseURL: raceTestBaseURL)
        let established = Flag()
        await screen.setSessionEstablishedHandler { await established.set() }

        let call = Task { try await screen.currentHousehold() }
        await transport.waitUntilHeld(.refresh)
        let renewed = TokenPair(accessToken: "access-renewed", refreshToken: "refresh-renewed")
        await transport.release(.refresh, with: .renewed(renewed))

        let household = try await call.value
        XCTAssertEqual(household?.name, "Casa Teste")
        XCTAssertEqual(KeychainTokenStore.read(), renewed)
        let refreshTokensSent = await transport.refreshRequestTokens()
        XCTAssertEqual(refreshTokensSent, ["refresh-old"])
        let bearers = await transport.householdBearers()
        XCTAssertEqual(bearers, ["Bearer access-old", "Bearer access-renewed"], "a requisição volta com o par novo")
        let didEstablish = await established.value
        XCTAssertTrue(didEstablish)
        let revoked = await transport.logoutRefreshTokens()
        XCTAssertEqual(revoked, [], "nada é revogado quando a sessão não mudou")
    }

    /// De ponta a ponta, na mesma instância: a renovação da sessão anterior, recusada depois
    /// de um login novo, não manda a conta nova para a tela de entrar.
    @MainActor
    func testRefusedRenewalOfPreviousSessionDoesNotSignNewAccountOut() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access-stale", refreshToken: "refresh-old"))
        let transport = HeldResponseTransport(hold: [.refresh])
        let clearer = FakeAccountNotificationClearer()
        let device = FakeDevicePushSession()
        let store = SessionStore(
            apiClient: APIClient(transport: transport, baseURL: raceTestBaseURL),
            notificationClearer: clearer,
            devicePush: device
        )

        let hydrating = Task { await store.hydrate() }
        await transport.waitUntilHeld(.refresh)
        try await store.signIn(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)
        XCTAssertEqual(store.state, .inHousehold)

        await transport.release(.refresh, with: .refused)
        await hydrating.value

        XCTAssertEqual(store.state, .inHousehold, "a recusa da sessão anterior não derruba a conta nova")
        XCTAssertEqual(KeychainTokenStore.read(), newLoginPair)
        XCTAssertEqual(device.signOutCount, 0, "o aparelho continua registrado para a conta nova")
        XCTAssertEqual(clearer.clearCount, 0)
    }

    private func assertEndsAsSessionExpired<T: Sendable>(
        _ task: Task<T, Error>, file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            _ = try await task.value
            XCTFail("a requisição deveria terminar como sessão encerrada", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? APIClientError, .sessionExpired, file: file, line: line)
        }
    }

    /// O pedido de revogação sai sem ninguém esperar por ele; o prazo só limita a espera
    /// quando ele não sai.
    private func assertLogoutArrives(
        of refreshToken: String, on transport: HeldResponseTransport, file: StaticString = #filePath, line: UInt = #line
    ) async {
        let arrived = expectation(description: "o par descartado é mandado para revogação")
        let waiter = Task {
            await transport.waitForLogout(of: refreshToken)
            arrived.fulfill()
        }
        await fulfillment(of: [arrived], timeout: 5)
        waiter.cancel()
    }
}

