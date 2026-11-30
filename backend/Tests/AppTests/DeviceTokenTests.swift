@testable import App
import Fluent
import FluentSQL
import Foundation
import FridgeMagnetShared
import PostgresNIO
import XCTVapor

/// Cobre os oito casos de `<behavior>` da Task 2 do plano 01-11 (registro de device token
/// escopado por casa, IDENT-05/IDENT-06; a rota de push de teste; o boot falhando de forma
/// clara sem credenciais de APNs) mais a correção de ambiente da opção c aprovada em D-16.
/// O envio de push nestes testes sempre passa por `FakePushClient` — nenhum teste fala com o
/// APNs de verdade.
final class DeviceTokenTests: XCTestCase {
    // MARK: Helpers de request (mesmo padrão de InviteTests/RoleEnforcementTests)

    private static func postHousehold(
        app: Application,
        bearer: String,
        name: String = "Família Silva"
    ) async throws -> HouseholdDTO {
        var captured: HouseholdDTO?
        try await app.testable().test(
            .POST, "/api/v1/households",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(["name": name], as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                captured = try res.content.decode(HouseholdDTO.self)
            }
        )
        return try XCTUnwrap(captured)
    }

    private static func postInvite(app: Application, bearer: String) async throws -> InviteDTO {
        var captured: InviteDTO?
        try await app.testable().test(
            .POST, "/api/v1/households/current/invites",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .created)
                captured = try res.content.decode(InviteDTO.self)
            }
        )
        return try XCTUnwrap(captured)
    }

    private static func postJoin(app: Application, bearer: String, code: String) async throws {
        try await app.testable().test(
            .POST, "/api/v1/households/join",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(JoinHouseholdRequest(code: code), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
            }
        )
    }

    /// Junta `memberBearer` à casa de `adminBearer` como `.adulto`, via convite real.
    private static func joinAsAdulto(app: Application, adminBearer: String, memberBearer: String) async throws {
        let invite = try await Self.postInvite(app: app, bearer: adminBearer)
        try await Self.postJoin(app: app, bearer: memberBearer, code: invite.code)
    }

    private static func makeUserAndToken(
        app: Application,
        displayName: String? = nil
    ) async throws -> (id: UUID, token: String) {
        let user = try await TestSupport.createTestUser(app: app, displayName: displayName)
        let userID = try user.requireID()
        let token = try await TestSupport.makeAccessToken(app: app, userID: userID)
        return (userID, token)
    }

    private static func postDevice(
        app: Application,
        bearer: String?,
        body: DeviceRegistrationRequest
    ) async throws -> (status: HTTPStatus, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedError: APIErrorResponse?
        try await app.testable().test(
            .POST, "/api/v1/devices",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                if let bearer {
                    req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                }
                try req.content.encode(body, as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status != .created, res.status != .ok {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedError)
    }

    private static func fetchDeviceTokenRow(
        app: Application,
        householdID: UUID?,
        userID: UUID? = nil,
        apnsToken: String
    ) async throws -> (userID: UUID, householdID: UUID, environment: String, updatedAt: Date)? {
        try await TestSupport.withAppRoleConnection(app: app, householdID: householdID, userID: userID) { sql in
            guard let row = try await sql.raw(
                "SELECT user_id, household_id, environment, updated_at FROM device_tokens WHERE apns_token = \(bind: apnsToken)"
            ).first() else {
                return nil
            }
            return (
                try row.decode(column: "user_id", as: UUID.self),
                try row.decode(column: "household_id", as: UUID.self),
                try row.decode(column: "environment", as: String.self),
                try row.decode(column: "updated_at", as: Date.self)
            )
        }
    }

    private static func countDeviceTokenRows(
        app: Application,
        householdID: UUID?,
        userID: UUID? = nil,
        apnsToken: String
    ) async throws -> Int {
        try await TestSupport.withAppRoleConnection(app: app, householdID: householdID, userID: userID) { sql in
            try await sql.raw(
                "SELECT * FROM device_tokens WHERE apns_token = \(bind: apnsToken)"
            ).all().count
        }
    }

    private static func loginWithApple(app: Application) async throws -> SessionResponse {
        let identityToken = try await TestSupport.makeAppleIdentityToken(subject: UUID().uuidString)
        var captured: SessionResponse?
        try await app.testable().test(
            .POST, "/api/v1/auth/session",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                try req.content.encode(SessionRequest(provider: .apple, identityToken: identityToken), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
                captured = try res.content.decode(SessionResponse.self)
            }
        )
        return try XCTUnwrap(captured)
    }

    private static func postLogout(app: Application, refreshToken: String, apnsToken: String?) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .POST, "/api/v1/auth/logout",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                try req.content.encode(LogoutRequest(refreshToken: refreshToken, apnsToken: apnsToken), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }

    private static func postRefresh(app: Application, refreshToken: String) async throws -> (status: HTTPStatus, session: SessionResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var captured: SessionResponse?
        try await app.testable().test(
            .POST, "/api/v1/auth/refresh",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                try req.content.encode(RefreshRequest(refreshToken: refreshToken), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status == .ok {
                    captured = try res.content.decode(SessionResponse.self)
                }
            }
        )
        return (capturedStatus, captured)
    }

    private static func fetchMembers(app: Application, bearer: String) async throws -> [MemberDTO] {
        var captured: [MemberDTO]?
        try await app.testable().test(
            .GET, "/api/v1/households/current/members",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
                captured = try res.content.decode([MemberDTO].self)
            }
        )
        return try XCTUnwrap(captured)
    }

    private static func deleteRequest(app: Application, bearer: String, path: String) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .DELETE, path,
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }

    private static func postMentionRecado(
        app: Application,
        bearer: String,
        mentionedUserIDs: [UUID]
    ) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .POST, "/api/v1/recados",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(
                    CreateRecadoRequest(text: "Reunião da escola amanhã", mentionedUserIDs: mentionedUserIDs),
                    as: .json
                )
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }

    // MARK: POST /api/v1/devices — registro escopado no servidor (IDENT-05, IDENT-06)

    func testRegisterNewDeviceScopesToServerResolvedIdentityIgnoringBodyOverride() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)

            // Corpo bruto (não `DeviceRegistrationRequest`, que nem carrega esses campos)
            // com `userId`/`householdId` forjados — a decodificação ignora as chaves que o
            // tipo não declara, então isto prova que o servidor nunca lê esses valores do
            // request (IDENT-06), mesmo que estejam no JSON.
            let bogusUserID = UUID()
            let bogusHouseholdID = UUID()
            var capturedStatus: HTTPStatus = .internalServerError
            try await app.testable().test(
                .POST, "/api/v1/devices",
                beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                    req.headers.bearerAuthorization = BearerAuthorization(token: admin.token)
                    try req.content.encode([
                        "apnsToken": "device-token-1",
                        "platform": "ios",
                        "environment": "sandbox",
                        "userId": bogusUserID.uuidString,
                        "householdId": bogusHouseholdID.uuidString,
                    ], as: .json)
                },
                afterResponse: { (res: XCTHTTPResponse) async throws in
                    capturedStatus = res.status
                }
            )
            XCTAssertEqual(capturedStatus, .created)

            let row = try await Self.fetchDeviceTokenRow(app: app, householdID: household.id, apnsToken: "device-token-1")
            let unwrapped = try XCTUnwrap(row)
            XCTAssertEqual(unwrapped.userID, admin.id)
            XCTAssertEqual(unwrapped.householdID, household.id)
            XCTAssertNotEqual(unwrapped.userID, bogusUserID)
            XCTAssertNotEqual(unwrapped.householdID, bogusHouseholdID)
        }
    }

    func testReregisteringSameTokenUpdatesExistingRowWithoutDuplicate() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)

            let first = try await Self.postDevice(
                app: app, bearer: admin.token,
                body: DeviceRegistrationRequest(apnsToken: "device-token-2", platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(first.status, .created)
            let fetchedFirstRow = try await Self.fetchDeviceTokenRow(
                app: app, householdID: household.id, apnsToken: "device-token-2"
            )
            let firstRow = try XCTUnwrap(fetchedFirstRow)

            try await Task.sleep(nanoseconds: 10_000_000) // 10ms — garante updated_at mensurável

            let second = try await Self.postDevice(
                app: app, bearer: admin.token,
                body: DeviceRegistrationRequest(apnsToken: "device-token-2", platform: .macos, environment: .production)
            )
            XCTAssertEqual(second.status, .ok, "reenviar o mesmo apnsToken é uma atualização, não uma criação")

            let count = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: "device-token-2")
            XCTAssertEqual(count, 1, "reenviar o mesmo apnsToken nunca cria uma segunda linha")

            let fetchedSecondRow = try await Self.fetchDeviceTokenRow(
                app: app, householdID: household.id, apnsToken: "device-token-2"
            )
            let secondRow = try XCTUnwrap(fetchedSecondRow)
            XCTAssertGreaterThan(secondRow.updatedAt, firstRow.updatedAt)
            XCTAssertEqual(secondRow.environment, "production")
        }
    }

    func testDeviceMovingHouseholdsMovesRowInsteadOfDuplicating() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let householdA = try await Self.postHousehold(app: app, bearer: admin.token, name: "Casa A")

            let otherAdmin = try await Self.makeUserAndToken(app: app, displayName: "Admin B")
            let householdB = try await Self.postHousehold(app: app, bearer: otherAdmin.token, name: "Casa B")

            let token = "device-token-switch-households"
            let registerA = try await Self.postDevice(
                app: app, bearer: admin.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(registerA.status, .created)

            // Simula "o mesmo usuário passou a pertencer à casa B" sem depender de um fluxo
            // de sair/entrar (fora do escopo desta fase — ver 01-10): move só a linha de
            // `household_members` diretamente, usando as mesmas GUCs de sessão que a
            // produção usa (papel `fridgemagnet_app`, nunca `fridgemagnet_owner`). A cláusula
            // `user_id = app.current_user_id` da policy de `household_members`
            // (`CreateHouseholdSchema`) é o que torna esta linha visível/atualizável mesmo
            // já não estando mais em `household_id = A`.
            try await TestSupport.withAppRoleConnection(
                app: app, householdID: householdB.id, userID: admin.id
            ) { sql in
                try await sql.raw("""
                    UPDATE household_members SET household_id = \(bind: householdB.id)
                    WHERE user_id = \(bind: admin.id)
                    """).run()
            }

            let registerAgain = try await Self.postDevice(
                app: app, bearer: admin.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(registerAgain.status, .ok, "reregistro deve atualizar a linha existente, não criar outra")

            let countUnderA = try await Self.countDeviceTokenRows(app: app, householdID: householdA.id, apnsToken: token)
            XCTAssertEqual(countUnderA, 0, "a linha não pode mais aparecer sob o contexto da casa A")

            let countUnderB = try await Self.countDeviceTokenRows(app: app, householdID: householdB.id, apnsToken: token)
            XCTAssertEqual(countUnderB, 1, "a linha deve existir sob o contexto da nova casa B")
        }
    }

    func testCrossHouseholdSessionCannotReadDeviceTokensOfAnotherHousehold() async throws {
        try await TestSupport.withApp { app in
            let adminA = try await Self.makeUserAndToken(app: app, displayName: "Admin A")
            _ = try await Self.postHousehold(app: app, bearer: adminA.token, name: "Casa A")

            let adminB = try await Self.makeUserAndToken(app: app, displayName: "Admin B")
            let householdB = try await Self.postHousehold(app: app, bearer: adminB.token, name: "Casa B")

            let registerB = try await Self.postDevice(
                app: app, bearer: adminB.token,
                body: DeviceRegistrationRequest(apnsToken: "device-token-b", platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(registerB.status, .created)

            // Confere que o token existe mesmo, sob o contexto correto (B).
            let countUnderB = try await Self.countDeviceTokenRows(app: app, householdID: householdB.id, apnsToken: "device-token-b")
            XCTAssertEqual(countUnderB, 1)

            // Sessão de A (household_id=A, user_id=adminA) não enxerga o token de B: nem a
            // cláusula de household bate, nem a de user_id (adminA != adminB) — T-11-01.
            let countUnderA = try await Self.countDeviceTokenRows(
                app: app, householdID: nil, userID: adminA.id, apnsToken: "device-token-b"
            )
            XCTAssertEqual(countUnderA, 0, "uma sessão da casa A não pode ver device_tokens da casa B")
        }
    }

    // MARK: POST /api/v1/dev/push-test — só existe fora de `.testing`/produção (T-11-04)

    func testPushTestRouteDoesNotExistOutsideDevelopment() async throws {
        try await TestSupport.withApp { app in
            // `.testing` nunca chama `DeviceController.registerDevRoutes` — mesmo
            // código-caminho de `.production` (nenhum dos dois é `.development`, ver
            // `configure.swift`). A ausência é estrutural (a rota nunca é adicionada a
            // `app.routes`), não uma checagem em runtime.
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)

            var capturedStatus: HTTPStatus = .internalServerError
            try await app.testable().test(
                .POST, "/api/v1/dev/push-test",
                beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                    req.headers.bearerAuthorization = BearerAuthorization(token: admin.token)
                },
                afterResponse: { (res: XCTHTTPResponse) async throws in
                    capturedStatus = res.status
                }
            )
            XCTAssertEqual(capturedStatus, .notFound)
        }
    }

    func testPushTestRouteForbidsNonAdmin() async throws {
        try await TestSupport.withApp { app in
            // Registra a rota diretamente sobre esta `Application` de teste — o mesmo que
            // `configure.swift` faria se `app.environment == .development`. O gate de
            // ambiente em si é verificado por inspeção de código, não repetido aqui.
            try DeviceController.registerDevRoutes(app)

            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let adult = try await Self.makeUserAndToken(app: app, displayName: "Adulto")
            try await Self.joinAsAdulto(app: app, adminBearer: admin.token, memberBearer: adult.token)

            var capturedStatus: HTTPStatus = .internalServerError
            try await app.testable().test(
                .POST, "/api/v1/dev/push-test",
                beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                    req.headers.bearerAuthorization = BearerAuthorization(token: adult.token)
                },
                afterResponse: { (res: XCTHTTPResponse) async throws in
                    capturedStatus = res.status
                }
            )
            XCTAssertEqual(capturedStatus, .forbidden)
        }
    }

    // MARK: Boot falha sem credenciais de APNs (T-11-07)

    func testAPNSConfigFromEnvironmentFailsWithClearMessageWhenAnyVariableMissing() throws {
        let keys = ["APNS_KEY_ID", "APNS_TEAM_ID", "APNS_PRIVATE_KEY_P8", "APNS_TOPIC"]
        let originalValues = keys.reduce(into: [String: String?]()) { result, key in
            result[key] = ProcessInfo.processInfo.environment[key]
        }
        defer {
            for key in keys {
                if let value = originalValues[key] ?? nil {
                    setenv(key, value, 1)
                } else {
                    unsetenv(key)
                }
            }
        }

        func setAllFourPresent() {
            setenv("APNS_KEY_ID", "test-key-id", 1)
            setenv("APNS_TEAM_ID", "test-team-id", 1)
            setenv("APNS_PRIVATE_KEY_P8", "test-pem", 1)
            setenv("APNS_TOPIC", "com.fridgemagnet.app.test", 1)
        }

        setAllFourPresent()
        XCTAssertNoThrow(try APNSConfig.fromEnvironment(), "com as quatro presentes, a config carrega sem erro")

        for missingKey in keys {
            setAllFourPresent()
            unsetenv(missingKey)

            XCTAssertThrowsError(try APNSConfig.fromEnvironment()) { error in
                guard case let APNSConfig.LoadError.missingEnvironmentVariable(name) = error else {
                    return XCTFail("esperava missingEnvironmentVariable, achou \(error)")
                }
                XCTAssertEqual(name, missingKey, "a mensagem de erro precisa nomear exatamente a variável ausente")
            }
        }
    }

    // MARK: D-16 opção c — correção de ambiente no primeiro BadDeviceToken

    func testPushServiceCorrectsEnvironmentOnBadDeviceTokenAndRetriesOnce() async throws {
        try await TestSupport.withApp { app in
            try DeviceController.registerDevRoutes(app)

            let fakeClient = FakePushClient()
            app.pushService = PushService(client: fakeClient)

            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)

            let deviceToken = "device-token-bad-env"
            // Cliente declara `production` no registro — o `FakePushClient` vai simular que
            // isso está errado (o build real era sandbox), forçando o caminho de correção.
            let register = try await Self.postDevice(
                app: app, bearer: admin.token,
                body: DeviceRegistrationRequest(apnsToken: deviceToken, platform: .ios, environment: .production)
            )
            XCTAssertEqual(register.status, .created)

            await fakeClient.failOnce(forDeviceToken: deviceToken)

            var capturedStatus: HTTPStatus = .internalServerError
            try await app.testable().test(
                .POST, "/api/v1/dev/push-test",
                beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                    req.headers.bearerAuthorization = BearerAuthorization(token: admin.token)
                },
                afterResponse: { (res: XCTHTTPResponse) async throws in
                    capturedStatus = res.status
                }
            )
            XCTAssertEqual(capturedStatus, .ok)

            let sent = await fakeClient.sentNotifications
            XCTAssertEqual(sent.count, 1, "só o retry corrigido conta como envio bem-sucedido — a primeira tentativa falhou")
            XCTAssertEqual(sent.first?.environment, .sandbox, "BadDeviceToken em production deve corrigir para sandbox")

            let fetchedRow = try await Self.fetchDeviceTokenRow(
                app: app, householdID: household.id, apnsToken: deviceToken
            )
            let row = try XCTUnwrap(fetchedRow)
            XCTAssertEqual(row.environment, "sandbox", "a linha precisa ficar com o ambiente corrigido gravado")
        }
    }

    // MARK: C1 — transferência do aparelho entre contas (migração AddDeviceTokenClaim)

    private static func claimViaSQL(
        app: Application,
        householdID: UUID?,
        userID: UUID?,
        token: String
    ) async throws -> String {
        try await TestSupport.withAppRoleConnection(app: app, householdID: householdID, userID: userID) { sql in
            let row = try await sql.raw(
                "SELECT claim_device_token(\(bind: token), 'ios', 'sandbox') AS outcome"
            ).first()
            return try XCTUnwrap(row).decode(column: "outcome", as: String.self)
        }
    }

    func testClaimFunctionMovesDeviceOfAnotherHouseholdToRequester() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let householdB = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let token = "device-token-claim-sql"
            let registered = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(registered.status, .created)

            let outcome = try await Self.claimViaSQL(app: app, householdID: householdB.id, userID: bruno.id, token: token)
            XCTAssertEqual(outcome, "updated")

            let fetched = try await Self.fetchDeviceTokenRow(app: app, householdID: householdB.id, apnsToken: token)
            let row = try XCTUnwrap(fetched, "a linha passa para a casa B")
            XCTAssertEqual(row.userID, bruno.id)
            XCTAssertEqual(row.householdID, householdB.id)
            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 0, "a casa A e a Ana não enxergam mais o aparelho")

            let fresh = try await Self.claimViaSQL(
                app: app, householdID: householdB.id, userID: bruno.id, token: "device-token-claim-new"
            )
            XCTAssertEqual(fresh, "created")
        }
    }

    func testClaimFunctionWithoutHouseholdReleasesDevice() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla")
            let token = "device-token-release-sql"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let outcome = try await Self.claimViaSQL(app: app, householdID: nil, userID: carla.id, token: token)
            XCTAssertEqual(outcome, "released")

            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 0, "conta sem casa no aparelho apaga a linha da conta anterior")
        }
    }

    func testClaimFunctionRefusesHouseholdTheRequesterIsNotIn() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            _ = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let token = "device-token-wrong-household"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            do {
                _ = try await Self.claimViaSQL(app: app, householdID: householdA.id, userID: bruno.id, token: token)
                XCTFail("contexto com casa de que o Bruno não é membro precisa ser recusado")
            } catch let error as PSQLError {
                // Só a recusa por filiação conta: antes da migração o erro é 42883 (função
                // inexistente) e este teste precisa falhar.
                XCTAssertEqual(error.serverInfo?[.sqlState], "42501", "a recusa é por filiação, não outro erro")
            } catch {
                XCTFail("erro inesperado, não veio do Postgres: \(String(reflecting: error))")
            }

            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 1, "a recusa não mexe na linha da Ana")
        }
    }

    /// Chama a função e exige que o Postgres a recuse com o `sqlState` dado — antes da
    /// migração o erro seria 42883 (função inexistente), e o teste falharia.
    private static func assertClaimRefused(
        app: Application,
        householdID: UUID?,
        userID: UUID?,
        token: String,
        sqlState: String,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        do {
            _ = try await claimViaSQL(app: app, householdID: householdID, userID: userID, token: token)
            XCTFail(message, file: file, line: line)
        } catch let error as PSQLError {
            XCTAssertEqual(error.serverInfo?[.sqlState], sqlState, message, file: file, line: line)
        } catch {
            XCTFail("erro inesperado, não veio do Postgres: \(String(reflecting: error))", file: file, line: line)
        }
    }

    func testClaimFunctionRefusesContextWithoutUser() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let token = "device-token-no-user-context"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            // Sem usuário e sem casa no contexto: sem a recusa, a função cairia no ramo
            // "sem casa" e apagaria o aparelho da Ana.
            try await Self.assertClaimRefused(
                app: app, householdID: nil, userID: nil, token: token, sqlState: "42501",
                "sem usuário no contexto a transferência é recusada"
            )

            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 1, "a recusa não mexe na linha da Ana")
        }
    }

    func testClaimFunctionRefusesEmptyToken() async throws {
        try await TestSupport.withApp { app in
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let householdB = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")

            try await Self.assertClaimRefused(
                app: app, householdID: householdB.id, userID: bruno.id, token: "", sqlState: "22023",
                "token vazio é recusado pela própria função"
            )

            let rows = try await Self.countDeviceTokenRows(
                app: app, householdID: householdB.id, userID: bruno.id, apnsToken: ""
            )
            XCTAssertEqual(rows, 0, "nenhuma linha com token vazio é gravada")
        }
    }

    func testClaimPolicyGivesRuntimeRoleNothing() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            _ = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let token = "device-token-policy-probe"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let visible = try await TestSupport.withAppRoleConnection(app: app) { sql in
                try await sql.raw("SELECT set_config('app.device_claim_token', \(bind: token), true)").run()
                return try await sql.raw(
                    "SELECT * FROM device_tokens WHERE apns_token = \(bind: token)"
                ).all().count
            }
            XCTAssertEqual(visible, 0, "ligar o ajuste direto no papel de runtime não abre a linha de ninguém")
        }
    }

    func testClaimFunctionIsClosedToPublicAndLeavesNoSetting() async throws {
        try await TestSupport.withApp { app in
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let householdB = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")

            let privileges = try await TestSupport.withAppRoleConnection(app: app) { sql in
                let row = try await sql.raw("""
                    SELECT
                        has_function_privilege('public', 'claim_device_token(text, text, text)', 'EXECUTE') AS public_can,
                        has_function_privilege('fridgemagnet_app', 'claim_device_token(text, text, text)', 'EXECUTE') AS app_can
                    """).first()
                let unwrapped = try XCTUnwrap(row)
                return (
                    try unwrapped.decode(column: "public_can", as: Bool.self),
                    try unwrapped.decode(column: "app_can", as: Bool.self)
                )
            }
            XCTAssertFalse(privileges.0, "a função não fica executável por qualquer papel")
            XCTAssertTrue(privileges.1)

            let leftover = try await TestSupport.withAppRoleConnection(
                app: app, householdID: householdB.id, userID: bruno.id
            ) { sql in
                try await sql.raw("SELECT claim_device_token('device-token-leftover', 'ios', 'sandbox')").run()
                let row = try await sql.raw(
                    "SELECT current_setting('app.device_claim_token', true) AS leftover"
                ).first()
                return try row?.decode(column: "leftover", as: String?.self) ?? nil
            }
            XCTAssertEqual(leftover ?? "", "", "o ajuste da transferência não sobra ligado na transação")
        }
    }

    func testDeviceReusedByAccountOfAnotherHouseholdStopsReceivingOldHouseholdMentions() async throws {
        try await TestSupport.withApp { app in
            let fakeClient = FakePushClient()
            app.pushService = PushService(client: fakeClient)

            let (householdA, membersA) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let mentioner = membersA[0]
            let ana = membersA[1]
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let householdB = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let token = "device-token-shared-ipad"

            let anaRegister = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(anaRegister.status, .created)

            // Controle: antes da troca, a menção à Ana chega no aparelho.
            let firstMention = try await Self.postMentionRecado(app: app, bearer: mentioner.token, mentionedUserIDs: [ana.userID])
            XCTAssertEqual(firstMention, .created)
            let sentBeforeAll = await fakeClient.sentNotifications
            XCTAssertEqual(sentBeforeAll.filter { $0.token == token }.count, 1)

            let brunoRegister = try await Self.postDevice(
                app: app, bearer: bruno.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(brunoRegister.status, .ok, "o aparelho passa para o Bruno, sem 409")

            let fetched = try await Self.fetchDeviceTokenRow(app: app, householdID: householdB.id, apnsToken: token)
            let row = try XCTUnwrap(fetched)
            XCTAssertEqual(row.userID, bruno.id)
            XCTAssertEqual(row.householdID, householdB.id)
            let underA = try await Self.countDeviceTokenRows(app: app, householdID: householdA.id, apnsToken: token)
            XCTAssertEqual(underA, 0)

            let secondMention = try await Self.postMentionRecado(app: app, bearer: mentioner.token, mentionedUserIDs: [ana.userID])
            XCTAssertEqual(secondMention, .created)
            let sentAfterAll = await fakeClient.sentNotifications
            XCTAssertEqual(
                sentAfterAll.filter { $0.token == token }.count, 1,
                "a menção à Ana não chega mais no aparelho que agora é do Bruno"
            )
        }
    }

    func testAccountWithoutHouseholdRegisteringKnownDeviceReleasesIt() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let householdA = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla")
            let token = "device-token-no-household"
            _ = try await Self.postDevice(
                app: app, bearer: ana.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let carlaRegister = try await Self.postDevice(
                app: app, bearer: carla.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(carlaRegister.status, .forbidden)
            XCTAssertEqual(carlaRegister.error?.code, .forbidden)

            let underA = try await Self.countDeviceTokenRows(
                app: app, householdID: householdA.id, userID: ana.id, apnsToken: token
            )
            XCTAssertEqual(underA, 0, "a conta anterior perde o aparelho mesmo quando a atual não tem casa")
        }
    }

    // MARK: A1 — saída e remoção desligam o aparelho

    func testRemovingMemberDeletesTheirDevicesInThatHousehold() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let admin = members[0]
            let maria = members[1]
            let token = "device-token-removed-member"
            let registered = try await Self.postDevice(
                app: app, bearer: maria.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )
            XCTAssertEqual(registered.status, .created)

            let list = try await Self.fetchMembers(app: app, bearer: admin.token)
            let mariaMembership = try XCTUnwrap(list.first { $0.userID == maria.userID })
            let status = try await Self.deleteRequest(
                app: app, bearer: admin.token,
                path: "/api/v1/households/current/members/\(mariaMembership.id.uuidString)"
            )
            XCTAssertEqual(status, .noContent)

            let underHousehold = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: token)
            XCTAssertEqual(underHousehold, 0, "a casa não guarda o aparelho de quem foi removido")
            let underMaria = try await Self.countDeviceTokenRows(
                app: app, householdID: nil, userID: maria.userID, apnsToken: token
            )
            XCTAssertEqual(underMaria, 0, "a linha foi apagada, não só escondida")
        }
    }

    func testRemovingMemberKeepsOtherMembersDevices() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let admin = members[0]
            let maria = members[1]
            let adminToken = "device-token-admin-stays"
            _ = try await Self.postDevice(
                app: app, bearer: admin.token,
                body: DeviceRegistrationRequest(apnsToken: adminToken, platform: .ios, environment: .sandbox)
            )

            let list = try await Self.fetchMembers(app: app, bearer: admin.token)
            let mariaMembership = try XCTUnwrap(list.first { $0.userID == maria.userID })
            _ = try await Self.deleteRequest(
                app: app, bearer: admin.token,
                path: "/api/v1/households/current/members/\(mariaMembership.id.uuidString)"
            )

            let adminRows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: adminToken)
            XCTAssertEqual(adminRows, 1)
        }
    }

    func testLeavingHouseholdDeletesOwnDevicesInThatHousehold() async throws {
        try await TestSupport.withApp { app in
            let (household, members) = try await TestSupport.makeHouseholdWithMembers(app: app, count: 2)
            let maria = members[1]
            let token = "device-token-left-household"
            _ = try await Self.postDevice(
                app: app, bearer: maria.token,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let status = try await Self.deleteRequest(
                app: app, bearer: maria.token, path: "/api/v1/households/current/membership"
            )
            XCTAssertEqual(status, .noContent)

            let underHousehold = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: token)
            XCTAssertEqual(underHousehold, 0)
            let underMaria = try await Self.countDeviceTokenRows(
                app: app, householdID: nil, userID: maria.userID, apnsToken: token
            )
            XCTAssertEqual(underMaria, 0)
        }
    }

    // MARK: A1 — logout desliga o aparelho

    func testLogoutWithDeviceTokenTurnsOffThatDeviceOnly() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            let household = try await Self.postHousehold(app: app, bearer: session.accessToken)
            let ipad = "device-token-logout-ipad"
            let iphone = "device-token-logout-iphone"
            for token in [ipad, iphone] {
                let registered = try await Self.postDevice(
                    app: app, bearer: session.accessToken,
                    body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
                )
                XCTAssertEqual(registered.status, .created)
            }

            let status = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: ipad)
            XCTAssertEqual(status, .noContent)

            let ipadRows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: ipad)
            XCTAssertEqual(ipadRows, 0, "o aparelho que saiu da conta para de receber avisos")
            let iphoneRows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: iphone)
            XCTAssertEqual(iphoneRows, 1, "os outros aparelhos da pessoa continuam recebendo")
        }
    }

    func testLogoutNeverTurnsOffAnotherUsersDevice() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            _ = try await Self.postHousehold(app: app, bearer: session.accessToken, name: "Casa X")
            let other = try await Self.makeUserAndToken(app: app, displayName: "Outra pessoa")
            let otherHousehold = try await Self.postHousehold(app: app, bearer: other.token, name: "Casa Y")
            let otherToken = "device-token-someone-else"
            _ = try await Self.postDevice(
                app: app, bearer: other.token,
                body: DeviceRegistrationRequest(apnsToken: otherToken, platform: .ios, environment: .sandbox)
            )

            let status = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: otherToken)
            XCTAssertEqual(status, .noContent)

            let rows = try await Self.countDeviceTokenRows(app: app, householdID: otherHousehold.id, apnsToken: otherToken)
            XCTAssertEqual(rows, 1, "o logout de uma conta nunca desliga o aparelho de outra")
        }
    }

    func testLogoutWithAlreadyRevokedSessionKeepsDevice() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            let household = try await Self.postHousehold(app: app, bearer: session.accessToken)
            let token = "device-token-revoked-session"
            _ = try await Self.postDevice(
                app: app, bearer: session.accessToken,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let first = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: nil)
            XCTAssertEqual(first, .noContent)
            let second = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: token)
            XCTAssertEqual(second, .noContent)

            let rows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: token)
            XCTAssertEqual(rows, 1, "refresh token já revogado não é credencial para desligar aparelho")
        }
    }

    /// A corrida do cliente com rede fraca: a renovação com R0 sai, a pessoa toca em "Sair da
    /// conta" e o logout sai com o mesmo R0 e o token do aparelho. O servidor processa a
    /// renovação primeiro (R0 → R1). O logout com R0 já rotacionado ainda é o fim daquela
    /// sessão: desliga o aparelho e derruba R1, mesmo que o app feche antes de a resposta da
    /// renovação chegar.
    func testLogoutWithRotatedRefreshTokenTurnsOffDeviceAndEndsRenewedSession() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            let household = try await Self.postHousehold(app: app, bearer: session.accessToken)
            let token = "device-token-logout-after-rotation"
            _ = try await Self.postDevice(
                app: app, bearer: session.accessToken,
                body: DeviceRegistrationRequest(apnsToken: token, platform: .ios, environment: .sandbox)
            )

            let renewed = try await Self.postRefresh(app: app, refreshToken: session.refreshToken)
            XCTAssertEqual(renewed.status, .ok)
            let descendant = try XCTUnwrap(renewed.session).refreshToken

            let status = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: token)
            XCTAssertEqual(status, .noContent)

            let rows = try await Self.countDeviceTokenRows(app: app, householdID: household.id, apnsToken: token)
            XCTAssertEqual(rows, 0, "o aparelho de quem saiu para de receber os avisos da conta")
            let afterLogout = try await Self.postRefresh(app: app, refreshToken: descendant)
            XCTAssertEqual(afterLogout.status, .unauthorized, "o par emitido pela renovação também morreu")
        }
    }

    func testLogoutWithRotatedRefreshTokenNeverTurnsOffAnotherUsersDevice() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            _ = try await Self.postHousehold(app: app, bearer: session.accessToken, name: "Casa X")
            let other = try await Self.makeUserAndToken(app: app, displayName: "Outra pessoa")
            let otherHousehold = try await Self.postHousehold(app: app, bearer: other.token, name: "Casa Y")
            let otherToken = "device-token-someone-else-rotated"
            _ = try await Self.postDevice(
                app: app, bearer: other.token,
                body: DeviceRegistrationRequest(apnsToken: otherToken, platform: .ios, environment: .sandbox)
            )
            let renewed = try await Self.postRefresh(app: app, refreshToken: session.refreshToken)
            XCTAssertEqual(renewed.status, .ok)

            let status = try await Self.postLogout(app: app, refreshToken: session.refreshToken, apnsToken: otherToken)
            XCTAssertEqual(status, .noContent)

            let rows = try await Self.countDeviceTokenRows(app: app, householdID: otherHousehold.id, apnsToken: otherToken)
            XCTAssertEqual(rows, 1, "o logout de uma conta nunca desliga o aparelho de outra")
        }
    }

    func testLogoutStillAnswersNoContentWhenTurningDeviceOffFails() async throws {
        try await TestSupport.withApp { app in
            let session = try await Self.loginWithApple(app: app)
            _ = try await Self.postHousehold(app: app, bearer: session.accessToken)

            // O Postgres não aceita o caractere nulo num texto: o apagar do aparelho falha
            // depois de a sessão já ter sido revogada.
            let status = try await Self.postLogout(
                app: app, refreshToken: session.refreshToken, apnsToken: "device-token-\u{0000}-broken"
            )
            XCTAssertEqual(status, .noContent, "o logout responde sempre 204, mesmo se desligar o aparelho falhar")

            var refreshStatus: HTTPStatus = .ok
            try await app.testable().test(
                .POST, "/api/v1/auth/refresh",
                beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                    try req.content.encode(RefreshRequest(refreshToken: session.refreshToken), as: .json)
                },
                afterResponse: { (res: XCTHTTPResponse) async throws in
                    refreshStatus = res.status
                }
            )
            XCTAssertEqual(refreshStatus, .unauthorized, "a sessão saiu de verdade, mesmo com a falha no aparelho")
        }
    }
}

/// Cliente falso de push — usado por `DeviceTokenTests` e por `RecadoMentionPushTests`
/// (plano 02-02), nenhum teste fala com o APNs de verdade. `failOnce(forDeviceToken:)` simula
/// exatamente um `BadDeviceToken` para o próximo envio a esse token; qualquer envio depois
/// disso (o retry corrigido de `PushService`) sucede e fica registrado em
/// `sentNotifications`. `failAlways(forDeviceToken:)` (plano 02-02) simula um token
/// permanentemente morto — cada envio a ele falha, num `Set` separado do de `failOnce` para
/// não alterar o comportamento existente do teste do D-16.
actor FakePushClient: PushClient {
    private(set) var sentNotifications: [(token: String, environment: APNSEnvironment, title: String, body: String)] = []
    private var tokensThatFailOnce: Set<String> = []
    private var tokensThatAlwaysFail: Set<String> = []

    func failOnce(forDeviceToken token: String) {
        tokensThatFailOnce.insert(token)
    }

    func failAlways(forDeviceToken token: String) {
        tokensThatAlwaysFail.insert(token)
    }

    func sendAlertNotification(
        deviceToken: String,
        environment: APNSEnvironment,
        title: String,
        body: String
    ) async throws {
        if tokensThatAlwaysFail.contains(deviceToken) {
            throw BadDeviceTokenError()
        }
        if tokensThatFailOnce.remove(deviceToken) != nil {
            throw BadDeviceTokenError()
        }
        sentNotifications.append((deviceToken, environment, title, body))
    }
}
