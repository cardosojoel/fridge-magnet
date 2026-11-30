@testable import App
import Fluent
import FluentSQL
import Foundation
import FridgeMagnetShared
import XCTVapor

/// A5 — uma casa por pessoa (decisão do Joel de 29/11/2026, item 1): o banco recusa a segunda
/// filiação, a migração se recusa a rodar sobre dados que já violam a regra sem apagar nada,
/// e a resolução de casa falha fechada em vez de sortear.
final class OneHouseholdPerUserTests: XCTestCase {
    private struct RollbackOnPurpose: Error {}

    // MARK: Helpers de request (mesmo molde de `MembershipTests`)

    private static func makeUserAndToken(app: Application, displayName: String? = nil) async throws -> (id: UUID, token: String) {
        let user = try await TestSupport.createTestUser(app: app, displayName: displayName)
        let userID = try user.requireID()
        let token = try await TestSupport.makeAccessToken(app: app, userID: userID)
        return (userID, token)
    }

    private static func postHousehold(
        app: Application,
        bearer: String,
        name: String = "Família Silva"
    ) async throws -> (status: HTTPStatus, dto: HouseholdDTO?, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedDTO: HouseholdDTO?
        var capturedError: APIErrorResponse?

        try await app.testable().test(
            .POST, "/api/v1/households",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(CreateHouseholdRequest(name: name), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status == .created {
                    capturedDTO = try res.content.decode(HouseholdDTO.self)
                } else {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedDTO, capturedError)
    }

    /// `postHousehold` que confere 201 e desembrulha — `XCTUnwrap` não aceita `await` dentro.
    private static func createdHousehold(
        app: Application,
        bearer: String,
        name: String = "Família Silva"
    ) async throws -> HouseholdDTO {
        let result = try await postHousehold(app: app, bearer: bearer, name: name)
        XCTAssertEqual(result.status, .created)
        return try XCTUnwrap(result.dto)
    }

    private static func postInvite(app: Application, bearer: String) async throws -> String {
        var captured: InviteDTO?
        try await app.testable().test(
            .POST, "/api/v1/households/current/invites",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .created)
                captured = try? res.content.decode(InviteDTO.self)
            }
        )
        return try XCTUnwrap(captured).code
    }

    private static func postJoin(
        app: Application,
        bearer: String,
        code: String
    ) async throws -> (status: HTTPStatus, dto: HouseholdDTO?, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedDTO: HouseholdDTO?
        var capturedError: APIErrorResponse?

        try await app.testable().test(
            .POST, "/api/v1/households/join",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(JoinHouseholdRequest(code: code), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status == .ok {
                    capturedDTO = try res.content.decode(HouseholdDTO.self)
                } else {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedDTO, capturedError)
    }

    private static func getCurrent(
        app: Application,
        bearer: String
    ) async throws -> (status: HTTPStatus, dto: HouseholdDTO?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedDTO: HouseholdDTO?

        try await app.testable().test(
            .GET, "/api/v1/households/current",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status == .ok {
                    capturedDTO = try res.content.decode(HouseholdDTO.self)
                }
            }
        )
        return (capturedStatus, capturedDTO)
    }

    // MARK: Testes

    func testDatabaseRefusesSecondMembershipForSameUser() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let houseA = try await Self.createdHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let houseB = try await Self.createdHousehold(app: app, bearer: bruno.token, name: "Casa B")
            XCTAssertNotEqual(houseA.id, houseB.id)

            do {
                try await TestSupport.withAppRoleConnection(app: app, householdID: houseB.id, userID: ana.id) { sql in
                    try await sql.raw("""
                        INSERT INTO household_members (id, household_id, user_id, role, created_at)
                        VALUES (\(bind: UUID()), \(bind: houseB.id), \(bind: ana.id), 'adulto', now())
                        """).run()
                }
                XCTFail("o banco aceitou a mesma pessoa em duas casas")
            } catch let error as any DatabaseError {
                XCTAssertTrue(error.isConstraintFailure, "a recusa é de restrição de unicidade")
            }
        }
    }

    /// Roda o mesmo SQL da migração numa transação do dono que desfaz tudo no fim: o índice é
    /// derrubado, a duplicata é criada, a migração se recusa e nada some. Também prova que a
    /// resolução de casa falha fechada com duas linhas.
    func testMigrationRefusesWhenSomeoneIsInTwoHouseholdsAndDeletesNothing() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            _ = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let houseB = try await Self.createdHousehold(app: app, bearer: bruno.token, name: "Casa B")

            do {
                try await app.db(.owner).transaction { database in
                    let sql = try XCTUnwrap(database as? any SQLDatabase)
                    try await sql.raw("SELECT set_config('app.current_user_id', \(bind: ana.id.uuidString), true)").run()
                    try await sql.raw("SELECT set_config('app.current_household_id', \(bind: houseB.id.uuidString), true)").run()
                    try await sql.raw("DROP INDEX \(unsafeRaw: AddOneHouseholdPerUser.indexName)").run()
                    try await sql.raw("""
                        INSERT INTO household_members (id, household_id, user_id, role, created_at)
                        VALUES (\(bind: UUID()), \(bind: houseB.id), \(bind: ana.id), 'adulto', now())
                        """).run()

                    try await sql.raw("SAVEPOINT antes_do_indice").run()
                    do {
                        try await AddOneHouseholdPerUser.createUniqueIndex(on: sql)
                        XCTFail("a migração rodou sobre uma pessoa em duas casas")
                    } catch {
                        XCTAssertTrue(
                            String(reflecting: error).contains("nada foi apagado"),
                            "a recusa diz o que aconteceu"
                        )
                    }
                    try await sql.raw("ROLLBACK TO SAVEPOINT antes_do_indice").run()

                    let row = try await sql.raw(
                        "SELECT count(*) AS n FROM household_members WHERE user_id = \(bind: ana.id)"
                    ).first()
                    XCTAssertEqual(try row?.decode(column: "n", as: Int.self), 2, "a migração não apagou nenhuma das duas filiações")

                    do {
                        _ = try await HouseholdContextMiddleware.membership(of: ana.id, on: database)
                        XCTFail("com duas filiações, a resolução de casa sorteou uma")
                    } catch is MultipleHouseholdMembershipsError {}

                    throw RollbackOnPurpose()
                }
                XCTFail("a transação deveria ter sido desfeita")
            } catch is RollbackOnPurpose {}

            let index = try await (app.db as! any SQLDatabase).raw(
                "SELECT 1 AS ok FROM pg_indexes WHERE indexname = \(bind: AddOneHouseholdPerUser.indexName)"
            ).first()
            XCTAssertNotNil(index, "o índice voltou com o ROLLBACK da transação de teste")
        }
    }

    func testHouseholdResolutionReturnsTheOnlyMembership() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.createdHousehold(app: app, bearer: ana.token, name: "Casa A")
            let nobody = try await Self.makeUserAndToken(app: app, displayName: "Sem casa")

            try await app.db.transaction { database in
                try await HouseholdContextMiddleware.applyCurrentUserContext(userID: ana.id, on: database)
                let found = try await HouseholdContextMiddleware.membership(of: ana.id, on: database)
                XCTAssertEqual(found?.$household.id, house.id)
            }
            try await app.db.transaction { database in
                try await HouseholdContextMiddleware.applyCurrentUserContext(userID: nobody.id, on: database)
                let none = try await HouseholdContextMiddleware.membership(of: nobody.id, on: database)
                XCTAssertNil(none)
            }
        }
    }
}
