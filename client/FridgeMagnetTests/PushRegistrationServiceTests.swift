import XCTest
import FridgeMagnetShared
import UserNotifications
@testable import FridgeMagnet

/// Transporte falso dedicado a `PushRegistrationServiceTests` — diferente do `FakeTransport`
/// de `APIClientRefreshTests.swift` (que faz `/auth/session` sempre falhar de propósito,
/// simulando credencial de provedor inválida), este aceita login sempre com sucesso e simula
/// renovação real (401 até o bearer virar o token pós-refresh, o mesmo padrão de
/// `APIClientRefreshTests.FakeTransport`), além de controlar separadamente quantas vezes
/// `POST /api/v1/devices` deve falhar antes de aceitar — o que permite provar a contagem
/// exata de tentativas do backoff (D-15).
actor PushTestTransport: APIClientTransport {
    private(set) var recordedRequests: [URLRequest] = []
    private var deviceRegistrationFailuresRemaining: Int
    private let deviceRegistrationAlwaysFails: Bool
    private var acceptedAccessToken: String
    private let refreshedAccessToken: String
    private let refreshedRefreshToken: String

    init(
        deviceRegistrationFailuresBeforeSuccess: Int = 0,
        deviceRegistrationAlwaysFails: Bool = false,
        acceptedAccessToken: String = "post-refresh-access",
        refreshedAccessToken: String = "post-refresh-access",
        refreshedRefreshToken: String = "post-refresh-refresh"
    ) {
        self.deviceRegistrationFailuresRemaining = deviceRegistrationFailuresBeforeSuccess
        self.deviceRegistrationAlwaysFails = deviceRegistrationAlwaysFails
        self.acceptedAccessToken = acceptedAccessToken
        self.refreshedAccessToken = refreshedAccessToken
        self.refreshedRefreshToken = refreshedRefreshToken
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        recordedRequests.append(request)
        let path = request.url!.path

        if path.hasSuffix("auth/refresh") {
            acceptedAccessToken = refreshedAccessToken
            return (try! ServerWire.encoder.encode(makeSession()), httpResponse(request.url!, 200))
        }

        if path.hasSuffix("auth/session") {
            acceptedAccessToken = refreshedAccessToken
            return (try! ServerWire.encoder.encode(makeSession()), httpResponse(request.url!, 200))
        }

        if path.hasSuffix("api/v1/devices") {
            if deviceRegistrationAlwaysFails {
                throw URLError(.networkConnectionLost)
            }
            if deviceRegistrationFailuresRemaining > 0 {
                deviceRegistrationFailuresRemaining -= 1
                throw URLError(.networkConnectionLost)
            }
            return (Data(), httpResponse(request.url!, 201))
        }

        // Rota autenticada genérica: só aceita o bearer atual — qualquer outro (incluindo
        // nil ou um access token velho) devolve 401, disparando a renovação automática de
        // `APIClient.send` (mesmo padrão de `APIClientRefreshTests`). O corpo devolvido é um
        // `HouseholdDTO` válido — `SessionStore.hydrate()`/`currentHousehold()` (usado por
        // `testRootViewStateRemainsInHouseholdAfterPrimerDecline`) decodifica isso de
        // verdade, não só checa o status.
        let bearer = request.value(forHTTPHeaderField: "Authorization")
        if bearer == "Bearer \(acceptedAccessToken)" {
            let household = HouseholdDTO(id: UUID(), name: "Casa Teste", memberCount: 1, myRole: .admin)
            return (try! ServerWire.encoder.encode(household), httpResponse(request.url!, 200))
        }
        return (Data(), httpResponse(request.url!, 401))
    }

    func requestCount(pathSuffix: String) -> Int {
        recordedRequests.filter { ($0.url?.path ?? "").hasSuffix(pathSuffix) }.count
    }

    /// Decodifica os corpos de todas as chamadas a `POST /api/v1/devices` — usado para
    /// afirmar hex do token/plataforma/ambiente (D-16).
    func deviceRegistrationBodies() -> [DeviceRegistrationRequest] {
        recordedRequests
            .filter { ($0.url?.path ?? "").hasSuffix("api/v1/devices") }
            .compactMap { $0.httpBody }
            .compactMap { try? JSONDecoder().decode(DeviceRegistrationRequest.self, from: $0) }
    }

    private func makeSession() -> SessionResponse {
        SessionResponse(accessToken: refreshedAccessToken, refreshToken: refreshedRefreshToken, expiresIn: 900, user: UserDTO(id: UUID()))
    }

    private func httpResponse(_ url: URL, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

/// Fake de `PushAuthorizationRequesting` — nenhum teste toca o prompt real do sistema.
actor FakeAuthorizationRequester: PushAuthorizationRequesting {
    private var result: Result<Bool, Error>
    private let status: UNAuthorizationStatus
    /// Roda dentro da leitura da permissão — simula algo acontecendo enquanto o status é lido.
    private let onStatusRead: (@MainActor @Sendable () -> Void)?
    private(set) var requestCount = 0

    init(
        result: Result<Bool, Error> = .success(true),
        status: UNAuthorizationStatus = .notDetermined,
        onStatusRead: (@MainActor @Sendable () -> Void)? = nil
    ) {
        self.result = result
        self.status = status
        self.onStatusRead = onStatusRead
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        requestCount += 1
        return try result.get()
    }

    func pushAuthorizationStatus() async -> UNAuthorizationStatus {
        if let onStatusRead {
            await onStatusRead()
        }
        return status
    }
}

/// Registro remoto falso — conta quantas vezes o app pediu um token ao sistema e quantas
/// vezes desregistrou o aparelho.
@MainActor
final class FakeRemoteNotificationRegistrar: RemoteNotificationRegistering {
    private(set) var registerCount = 0
    private(set) var unregisterCount = 0

    func registerForRemoteNotifications() {
        registerCount += 1
    }

    func unregisterForRemoteNotifications() {
        unregisterCount += 1
    }
}

/// Sleeper falso — devolve na hora e só registra os intervalos pedidos, para a suíte não
/// esperar segundos de verdade nem os testes de backoff ficarem lentos/flaky.
actor FakeBackoffSleeper: PushBackoffSleeping {
    private(set) var recordedDelays: [Double] = []

    func sleep(seconds: Double) async {
        recordedDelays.append(seconds)
    }
}

/// Dispara a saída da conta de dentro de uma espera do serviço — a pessoa tocando "Sair da
/// conta" no meio de um registro em andamento.
@MainActor
final class SignOutTrigger {
    weak var service: PushRegistrationService?

    func fire() {
        _ = service?.signOutDevice()
    }
}

/// Espera do backoff que roda uma ação em vez de esperar.
struct ActionBackoffSleeper: PushBackoffSleeping {
    let action: @MainActor @Sendable () -> Void

    func sleep(seconds: Double) async {
        await action()
    }
}

@MainActor
final class PushRegistrationServiceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        KeychainTokenStore.delete()
        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.lastKnownApnsTokenHex")
        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.primerShown")
    }

    override func tearDown() {
        KeychainTokenStore.delete()
        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.lastKnownApnsTokenHex")
        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.primerShown")
        super.tearDown()
    }

    private func url() -> URL { URL(string: "http://test.local")! }

    private func makeService(
        transport: PushTestTransport,
        authorizationResult: Result<Bool, Error> = .success(true),
        authorizationStatus: UNAuthorizationStatus = .notDetermined,
        remoteRegistrar: FakeRemoteNotificationRegistrar? = nil
    ) -> (PushRegistrationService, APIClient, FakeAuthorizationRequester, FakeBackoffSleeper) {
        let client = APIClient(transport: transport, baseURL: url())
        let requester = FakeAuthorizationRequester(result: authorizationResult, status: authorizationStatus)
        let sleeper = FakeBackoffSleeper()
        let service = PushRegistrationService(
            apiClient: client,
            notificationCenter: requester,
            sleeper: sleeper,
            remoteRegistrar: remoteRegistrar ?? FakeRemoteNotificationRegistrar()
        )
        return (service, client, requester, sleeper)
    }

    // MARK: - Task 1: registro, backoff, retomada, reregistro (D-15)

    func testDeviceTokenConvertedToHexAndRegisteredWithPlatformAndEnvironment() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport()
        let (service, _, _, _) = makeService(transport: transport)

        await service.registerDeviceToken(Data([0xDE, 0xAD, 0xBE, 0xEF]))

        let bodies = await transport.deviceRegistrationBodies()
        XCTAssertEqual(bodies.count, 1)
        XCTAssertEqual(bodies.first?.apnsToken, "deadbeef")
        #if os(iOS)
        XCTAssertEqual(bodies.first?.platform, .ios)
        #elseif os(macOS)
        XCTAssertEqual(bodies.first?.platform, .macos)
        #endif
        // D-16 opção c (01-11-SUMMARY.md): builds de teste/Debug sempre reportam sandbox —
        // o backend é quem corrige no primeiro BadDeviceToken, nunca o cliente infere.
        XCTAssertEqual(bodies.first?.environment, .sandbox)
    }

    func testNetworkFailureRetriesExactlyThreeTimesWithBackoff() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport(deviceRegistrationAlwaysFails: true)
        let (service, _, _, sleeper) = makeService(transport: transport)

        await service.registerDeviceToken(Data([0x01, 0x02]))

        let attempts = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(attempts, 3, "nem 1, nem infinitas — exatamente 3 tentativas")

        let delays = await sleeper.recordedDelays
        XCTAssertEqual(delays, [2, 8], "backoff exponencial entre as 3 tentativas")
    }

    func testPendingRegistrationSurvivesRelaunchAndResumesAtNextLaunch() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let failingTransport = PushTestTransport(deviceRegistrationAlwaysFails: true)
        let (firstLaunchService, _, _, _) = makeService(transport: failingTransport)

        await firstLaunchService.registerDeviceToken(Data([0xAA, 0xBB]))
        let attemptsBeforeRelaunch = await failingTransport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(attemptsBeforeRelaunch, 3, "as 3 tentativas do primeiro lançamento esgotaram sem sucesso")

        // "Relançamento" = uma nova instância de PushRegistrationService (processo novo),
        // agora contra um backend que aceita — o token pendente sobrevive porque foi
        // persistido em UserDefaults por `registerDeviceToken`, não guardado só em memória.
        let succeedingTransport = PushTestTransport()
        let (secondLaunchService, _, _, _) = makeService(transport: succeedingTransport)

        await secondLaunchService.resumePendingRegistrationIfNeeded()

        let bodies = await succeedingTransport.deviceRegistrationBodies()
        XCTAssertEqual(bodies.count, 1)
        XCTAssertEqual(bodies.first?.apnsToken, "aabb", "o mesmo token pendente é retomado, não um novo")
    }

    func testNewLoginTriggersNewDeviceRegistration() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport()
        let (service, client, _, _) = makeService(transport: transport)

        // Um device token já é conhecido de uma sessão anterior — o primeiro registro conta
        // como 1 tentativa.
        await service.registerDeviceToken(Data([0x01, 0x02, 0x03]))
        let countBeforeLogin = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(countBeforeLogin, 1)

        _ = try await client.createSession(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)

        let countAfterLogin = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(countAfterLogin, 2, "um novo login dispara um novo registro do token já conhecido")
    }

    func testSessionRenewalTriggersNewDeviceRegistration() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "old-refresh"))
        let transport = PushTestTransport(acceptedAccessToken: "post-refresh-access", refreshedAccessToken: "post-refresh-access")
        let (service, client, _, _) = makeService(transport: transport)

        await service.registerDeviceToken(Data([0x0A, 0x0B]))
        let countBeforeRenewal = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(countBeforeRenewal, 1)

        // O bearer salvo (`stale-access`) nunca bate no que o transporte aceita — força o
        // caminho de renovação de `APIClient.send` (401 → `/auth/refresh` → retentativa).
        _ = try? await client.send(path: "api/v1/generic", method: "GET", body: nil, requiresAuth: true)

        let countAfterRenewal = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(countAfterRenewal, 2, "uma renovação de sessão dispara um novo registro do token já conhecido")
    }

    func testFailureToRegisterForRemoteNotificationsDoesNotCrashOrBlockAnything() async throws {
        let transport = PushTestTransport()
        let (service, _, _, _) = makeService(transport: transport)

        // Nenhum caminho de push pode derrubar o app (T-12-02/D-14) — só não deve lançar nem
        // travar; nenhum estado observável muda.
        service.didFailToRegister(error: URLError(.notConnectedToInternet))

        XCTAssertFalse(service.hasShownPrimer, "uma falha do SO não marca o primer como mostrado nem altera nenhum outro estado")
    }

    // MARK: - Task 2: primer (D-13/D-14) não reaparece, decisão nunca toca o roteador

    func testPrimerDoesNotReappearAfterDecline() async throws {
        let transport = PushTestTransport()
        let (service, _, _, _) = makeService(transport: transport)

        XCTAssertFalse(service.hasShownPrimer)
        service.markPrimerShown()
        XCTAssertTrue(service.hasShownPrimer, "não reaparece depois de recusado")
    }

    func testPrimerDoesNotReappearAfterGrant() async throws {
        let transport = PushTestTransport()
        let (service, _, _, _) = makeService(transport: transport, authorizationResult: .success(true))

        XCTAssertFalse(service.hasShownPrimer)
        _ = await service.requestAuthorization()
        XCTAssertTrue(service.hasShownPrimer, "não reaparece depois de concedido")
    }

    func testRootViewStateRemainsInHouseholdAfterPrimerDecline() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport(acceptedAccessToken: "access", refreshedAccessToken: "access")
        let (service, client, _, _) = makeService(transport: transport)
        let sessionStore = SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer())
        await sessionStore.hydrate()
        XCTAssertEqual(sessionStore.state, .inHousehold)

        // Recusa (botão "Agora não" ou prompt negado) — o único efeito colateral é marcar o
        // primer como mostrado; nada no fluxo de push toca `SessionStore`.
        service.markPrimerShown()

        XCTAssertEqual(sessionStore.state, .inHousehold, "recusar o primer nunca altera o estado do roteador")
    }

    // MARK: - A16: token novo a cada abertura

    func testOpeningWithGrantedPermissionAsksSystemForToken() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, requester, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .authorized, remoteRegistrar: registrar
        )

        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 1)
        let prompts = await requester.requestCount
        XCTAssertEqual(prompts, 0, "abrir o app nunca mostra o pedido de permissão")
    }

    func testPermissionTurnedOnInSettingsAfterDenialRegistersOnNextOpening() async {
        let deniedRegistrar = FakeRemoteNotificationRegistrar()
        let (deniedService, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .denied, remoteRegistrar: deniedRegistrar
        )
        await deniedService.refreshRemoteRegistration()
        XCTAssertEqual(deniedRegistrar.registerCount, 0, "recusado: nada a pedir ao sistema")

        // A pessoa ligou em Ajustes e voltou ao app.
        let grantedRegistrar = FakeRemoteNotificationRegistrar()
        let (grantedService, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .authorized, remoteRegistrar: grantedRegistrar
        )
        await grantedService.refreshRemoteRegistration()
        XCTAssertEqual(grantedRegistrar.registerCount, 1)
    }

    func testProvisionalPermissionRegisters() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .provisional, remoteRegistrar: registrar
        )

        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 1)
    }

    func testUndecidedPermissionNeitherRegistersNorPrompts() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, requester, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .notDetermined, remoteRegistrar: registrar
        )

        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 0)
        let prompts = await requester.requestCount
        XCTAssertEqual(prompts, 0, "o primer continua sendo o único caminho até o pedido do sistema")
        XCTAssertFalse(service.hasShownPrimer)
    }

    func testEveryOpeningAsksAgain() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationStatus: .authorized, remoteRegistrar: registrar
        )

        await service.refreshRemoteRegistration()
        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 2, "o token pode mudar; cada abertura pede o atual")
    }

    func testGrantInPrimerAsksSystemForTokenAndDenialDoesNot() async {
        let grantRegistrar = FakeRemoteNotificationRegistrar()
        let (grantService, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationResult: .success(true), remoteRegistrar: grantRegistrar
        )
        _ = await grantService.requestAuthorization()
        XCTAssertEqual(grantRegistrar.registerCount, 1)

        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.primerShown")
        let denyRegistrar = FakeRemoteNotificationRegistrar()
        let (denyService, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationResult: .success(false), remoteRegistrar: denyRegistrar
        )
        _ = await denyService.requestAuthorization()
        XCTAssertEqual(denyRegistrar.registerCount, 0)
    }

    // MARK: - Decisão 4: desregistrar ao sair da conta

    func testSignOutDeviceUnregistersForgetsTokenAndReturnsIt() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(transport: PushTestTransport(), remoteRegistrar: registrar)
        await service.registerDeviceToken(Data([0xAA, 0xBB]))
        XCTAssertEqual(PushDeviceTokenStore.read(), "aabb")

        let returned = service.signOutDevice()

        XCTAssertEqual(returned, "aabb", "o logout leva ao servidor o token que o aparelho conhecia")
        XCTAssertNil(PushDeviceTokenStore.read(), "depois do desregistro o token guardado não vale mais")
        XCTAssertEqual(registrar.unregisterCount, 1)
    }

    func testSignOutDeviceWithoutKnownTokenStillUnregisters() {
        // O app hospedeiro usa o mesmo UserDefaults do app de verdade neste Mac; o `setUp` da
        // classe (Task 6) já limpa, e a linha abaixo deixa a premissa explícita no teste.
        UserDefaults.standard.removeObject(forKey: "com.fridgemagnet.push.lastKnownApnsTokenHex")
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(transport: PushTestTransport(), remoteRegistrar: registrar)

        XCTAssertNil(service.signOutDevice())
        XCTAssertEqual(registrar.unregisterCount, 1, "um pedido de token ainda sem resposta também perde o efeito")
    }

    func testTokenArrivingAfterSignOutIsNeitherSavedNorSent() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport()
        let (service, _, _, _) = makeService(transport: transport)
        _ = service.signOutDevice()

        // Resposta do sistema a um pedido feito antes da saída, chegando depois dela.
        await service.registerDeviceToken(Data([0x01, 0x02]))

        let attempts = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(attempts, 0, "o aparelho não volta para a conta que saiu")
        XCTAssertNil(PushDeviceTokenStore.read())
    }

    func testSignOutDuringBackoffStopsRemainingAttempts() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport(deviceRegistrationAlwaysFails: true)
        let trigger = SignOutTrigger()
        let service = PushRegistrationService(
            apiClient: APIClient(transport: transport, baseURL: url()),
            notificationCenter: FakeAuthorizationRequester(),
            sleeper: ActionBackoffSleeper { trigger.fire() },
            remoteRegistrar: FakeRemoteNotificationRegistrar()
        )
        trigger.service = service

        await service.registerDeviceToken(Data([0xAA, 0xBB]))

        let attempts = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(attempts, 1, "a saída no meio do intervalo cancela as tentativas seguintes")
    }

    func testSignOutWhileReadingPermissionDoesNotAskSystemForToken() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let trigger = SignOutTrigger()
        let service = PushRegistrationService(
            apiClient: APIClient(transport: PushTestTransport(), baseURL: url()),
            notificationCenter: FakeAuthorizationRequester(status: .authorized, onStatusRead: { trigger.fire() }),
            sleeper: FakeBackoffSleeper(),
            remoteRegistrar: registrar
        )
        trigger.service = service

        await service.refreshRemoteRegistration()

        XCTAssertEqual(registrar.registerCount, 0, "a conta saiu enquanto a permissão era lida: nada de token novo")
        XCTAssertEqual(registrar.unregisterCount, 1)
    }

    func testPermissionGrantedAfterSignOutDoesNotAskSystemForToken() async {
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, _, _, _) = makeService(
            transport: PushTestTransport(), authorizationResult: .success(true), remoteRegistrar: registrar
        )
        _ = service.signOutDevice()

        let granted = await service.requestAuthorization()

        XCTAssertTrue(granted)
        XCTAssertEqual(registrar.registerCount, 0, "sem conta no aparelho, o \"permitir\" não pede token")
    }

    func testNextSignInAsksSystemForFreshTokenAndNeverResendsTheOldOne() async throws {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh"))
        let transport = PushTestTransport()
        let registrar = FakeRemoteNotificationRegistrar()
        let (service, client, _, _) = makeService(
            transport: transport, authorizationStatus: .authorized, remoteRegistrar: registrar
        )
        await service.registerDeviceToken(Data([0xAA, 0xBB]))
        _ = service.signOutDevice()

        await service.refreshRemoteRegistration()
        XCTAssertEqual(registrar.registerCount, 0, "sem conta no aparelho, nada de token")

        _ = try await client.createSession(provider: .apple, identityToken: "tok", displayName: nil, gender: nil)
        let afterLogin = await transport.requestCount(pathSuffix: "api/v1/devices")
        // `createSession` dispara o reenvio do token guardado antes de `resumeAfterSignIn()`;
        // quem barra aqui é o token já apagado por `signOutDevice()`: o reenvio não acha nada
        // guardado e volta antes mesmo de olhar o estado "conta fora do aparelho".
        XCTAssertEqual(
            afterLogin, 1,
            "o login não reenvia nada: o token guardado foi apagado por signOutDevice"
        )

        service.resumeAfterSignIn()
        // Com o registro religado, os dois caminhos que reenviam o token guardado (retomada no
        // lançamento e renovação de sessão) não podem achar o token de antes do desregistro.
        await service.resumePendingRegistrationIfNeeded()
        KeychainTokenStore.save(TokenPair(accessToken: "stale-access", refreshToken: "old-refresh"))
        _ = try? await client.send(path: "api/v1/generic", method: "GET", body: nil, requiresAuth: true)
        let afterResume = await transport.requestCount(pathSuffix: "api/v1/devices")
        XCTAssertEqual(afterResume, 1, "o token de antes do desregistro foi esquecido: lançamento e renovação não o reenviam")

        await service.refreshRemoteRegistration()
        XCTAssertEqual(registrar.registerCount, 1, "a próxima conta, ao chegar à casa, pede ao sistema um token novo")

        await service.registerDeviceToken(Data([0xCC, 0xDD]))
        let bodies = await transport.deviceRegistrationBodies()
        XCTAssertEqual(bodies.map(\.apnsToken), ["aabb", "ccdd"])
        XCTAssertEqual(PushDeviceTokenStore.read(), "ccdd")
    }
}
