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

    // MARK: join e create (A5)

    func testMemberOfOneHouseholdCannotJoinAnother() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let houseA = try await Self.createdHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let houseB = try await Self.createdHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let codeB = try await Self.postInvite(app: app, bearer: bruno.token)

            let attempt = try await Self.postJoin(app: app, bearer: ana.token, code: codeB)

            XCTAssertEqual(attempt.status, .conflict)
            XCTAssertEqual(attempt.error?.code, .alreadyMember)
            XCTAssertEqual(attempt.error?.message, "Você já pertence a uma casa.", "mesma resposta de criar casa")
            let anaNow = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(anaNow.dto?.id, houseA.id, "Ana continua só na casa A")
            let brunoNow = try await Self.getCurrent(app: app, bearer: bruno.token)
            XCTAssertEqual(brunoNow.dto?.id, houseB.id)
            XCTAssertEqual(brunoNow.dto?.memberCount, 1, "a casa B não ganhou ninguém")
        }
    }

    func testSameUserJoiningTwoHouseholdsAtOnceEndsInExactlyOne() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            _ = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let codeA = try await Self.postInvite(app: app, bearer: ana.token)
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            _ = try await Self.postHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let codeB = try await Self.postInvite(app: app, bearer: bruno.token)

            for round in 0..<5 {
                let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla \(round)")
                async let intoA = Self.postJoin(app: app, bearer: carla.token, code: codeA)
                async let intoB = Self.postJoin(app: app, bearer: carla.token, code: codeB)
                let (resultA, resultB) = try await (intoA, intoB)

                let statuses = [resultA.status, resultB.status]
                XCTAssertEqual(statuses.filter { $0 == .ok }.count, 1, "rodada \(round): uma entrada só")
                XCTAssertEqual(statuses.filter { $0 == .conflict }.count, 1, "rodada \(round): a outra é recusada, nunca 500")
                XCTAssertEqual([resultA.error?.code, resultB.error?.code].compactMap { $0 }, [.alreadyMember])
                let current = try await Self.getCurrent(app: app, bearer: carla.token)
                let winner = resultA.status == .ok ? resultA.dto?.id : resultB.dto?.id
                XCTAssertEqual(current.dto?.id, winner, "rodada \(round): a casa resolvida é a que aceitou")
            }
            let countA = try await Self.getCurrent(app: app, bearer: ana.token).dto?.memberCount ?? 0
            let countB = try await Self.getCurrent(app: app, bearer: bruno.token).dto?.memberCount ?? 0
            XCTAssertEqual(countA + countB, 2 + 5, "cada Carla entrou em exatamente uma casa")
        }
    }

    func testSameUserCreatingAndJoiningAtOnceEndsInExactlyOne() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            _ = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa A")
            let codeA = try await Self.postInvite(app: app, bearer: ana.token)

            for round in 0..<5 {
                let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla \(round)")
                async let creating = Self.postHousehold(app: app, bearer: carla.token, name: "Casa da Carla \(round)")
                async let joining = Self.postJoin(app: app, bearer: carla.token, code: codeA)
                let (created, joined) = try await (creating, joining)

                let successes = [created.status == .created, joined.status == .ok].filter { $0 }.count
                XCTAssertEqual(successes, 1, "rodada \(round): criar ou entrar, nunca os dois")
                let refusal = created.status == .created ? joined : created
                XCTAssertEqual(refusal.status, .conflict, "rodada \(round): nunca 500")
                XCTAssertEqual(refusal.error?.code, .alreadyMember)
                let current = try await Self.getCurrent(app: app, bearer: carla.token)
                XCTAssertEqual(current.status, .ok)
            }
        }
    }

    func testSameUserCreatingTwiceAtOnceEndsInExactlyOne() async throws {
        try await TestSupport.withApp { app in
            for round in 0..<5 {
                let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla \(round)")
                async let first = Self.postHousehold(app: app, bearer: carla.token, name: "Primeira \(round)")
                async let second = Self.postHousehold(app: app, bearer: carla.token, name: "Segunda \(round)")
                let (one, two) = try await (first, second)

                XCTAssertEqual([one.status.code, two.status.code].sorted(), [201, 409], "rodada \(round)")
                XCTAssertEqual([one.error?.code, two.error?.code].compactMap { $0 }, [.alreadyMember])
                let current = try await Self.getCurrent(app: app, bearer: carla.token)
                let winner = one.status == .created ? one.dto?.id : two.dto?.id
                XCTAssertEqual(current.dto?.id, winner)
            }
        }
    }

    /// Ramo do índice em `join`, com ordem fixa: a filiação da Carla na casa A foi gravada e
    /// ainda não confirmada (outro aparelho dela, no meio da própria transação). O `join` na
    /// casa B não a enxerga nas duas leituras, chega à gravação e fica parado no índice de uma
    /// casa por pessoa até o COMMIT; aí o banco recusa, e a resposta é 409, nunca 500.
    func testJoinBlockedByAnUncommittedMembershipElsewhereGetsConflict() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let houseA = try await Self.createdHousehold(app: app, bearer: ana.token, name: "Casa A")
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let houseB = try await Self.createdHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let codeB = try await Self.postInvite(app: app, bearer: bruno.token)
            let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla")
            let carlaID = carla.id
            let carlaToken = carla.token
            let houseAID = houseA.id

            let joined = try await TestSupport.whileBlockingRequest(
                app: app,
                householdID: houseAID,
                hold: { sql in
                    try await Self.insertMembership(userID: carlaID, householdID: houseAID, on: sql)
                },
                blockedRequest: { try await Self.postJoin(app: app, bearer: carlaToken, code: codeB) }
            )

            XCTAssertEqual(joined.status, .conflict, "o índice barrou a segunda casa: 409, nunca 500")
            XCTAssertEqual(joined.error?.code, .alreadyMember)
            XCTAssertEqual(joined.error?.message, "Você já pertence a uma casa.")
            let carlaNow = try await Self.getCurrent(app: app, bearer: carla.token)
            XCTAssertEqual(carlaNow.dto?.id, houseA.id, "Carla ficou só na casa que confirmou primeiro")
            let brunoNow = try await Self.getCurrent(app: app, bearer: bruno.token)
            XCTAssertEqual(brunoNow.dto?.id, houseB.id)
            XCTAssertEqual(brunoNow.dto?.memberCount, 1, "a casa B não ganhou ninguém")
        }
    }

    /// Ramo do índice em `create`, com a mesma ordem fixa: a casa nova já foi gravada quando a
    /// filiação esbarra no índice. A recusa sai como 409 e o ROLLBACK leva a casa junto, então
    /// a Carla continua resolvendo só a casa A.
    func testCreateBlockedByAnUncommittedMembershipElsewhereGetsConflict() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let houseA = try await Self.createdHousehold(app: app, bearer: ana.token, name: "Casa A")
            let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla")
            let carlaID = carla.id
            let carlaToken = carla.token
            let houseAID = houseA.id

            let created = try await TestSupport.whileBlockingRequest(
                app: app,
                householdID: houseAID,
                hold: { sql in
                    try await Self.insertMembership(userID: carlaID, householdID: houseAID, on: sql)
                },
                blockedRequest: { try await Self.postHousehold(app: app, bearer: carlaToken, name: "Casa da Carla") }
            )

            XCTAssertEqual(created.status, .conflict, "o índice barrou a segunda casa: 409, nunca 500")
            XCTAssertEqual(created.error?.code, .alreadyMember)
            XCTAssertNil(created.dto)
            let carlaNow = try await Self.getCurrent(app: app, bearer: carla.token)
            XCTAssertEqual(carlaNow.dto?.id, houseA.id)
        }
    }

    /// Releitura da filiação depois da trava em `join`, com ordem fixa: o pedido da Carla
    /// passou pela primeira leitura (sem casa) e fica parado na trava da casa B; enquanto
    /// isso outro `join` dela na mesma casa termina. A releitura acha essa filiação e responde
    /// o 200 idempotente, em vez de tentar a segunda linha e receber a recusa do banco.
    func testJoinWaitingOnLockWhileSameUserJoinsSameHouseholdIsIdempotent() async throws {
        try await TestSupport.withApp { app in
            let bruno = try await Self.makeUserAndToken(app: app, displayName: "Bruno")
            let houseB = try await Self.createdHousehold(app: app, bearer: bruno.token, name: "Casa B")
            let codeB = try await Self.postInvite(app: app, bearer: bruno.token)
            let carla = try await Self.makeUserAndToken(app: app, displayName: "Carla")
            let carlaID = carla.id
            let carlaToken = carla.token
            let houseBID = houseB.id

            let joined = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: houseBID,
                blockedRequest: { try await Self.postJoin(app: app, bearer: carlaToken, code: codeB) },
                beforeReleasing: { sql in
                    try await Self.insertMembership(userID: carlaID, householdID: houseBID, on: sql)
                }
            )

            XCTAssertEqual(joined.status, .ok, "a mesma casa, que entrou enquanto este esperava: 200 idempotente")
            XCTAssertEqual(joined.dto?.id, houseB.id)
            XCTAssertEqual(joined.dto?.memberCount, 2, "nenhuma segunda linha")
            XCTAssertEqual(joined.dto?.myRole, .adulto)
        }
    }

    /// A8 — o `join` parado na trava da casa enquanto o último membro a apaga. A trava e a
    /// exclusão são feitas numa conexão separada do papel de runtime, para a ordem ser
    /// determinística: o `join` só segue depois do COMMIT, a trava volta nula e a resposta é
    /// 410, nunca 500 nem uma filiação numa casa que sumiu. A exclusão aqui é SQL direto de
    /// propósito: o que este teste prova é o `join`, não a rota de saída (Task 4).
    func testJoinWaitingOnLockWhenHouseholdIsDeletedGetsGone() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let house = try await Self.createdHousehold(app: app, bearer: admin.token, name: "Casa que some")
            let code = try await Self.postInvite(app: app, bearer: admin.token)
            let joiner = try await Self.makeUserAndToken(app: app, displayName: "Chegando")
            let joinerToken = joiner.token
            let houseID = house.id

            let joined = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: houseID,
                blockedRequest: { try await Self.postJoin(app: app, bearer: joinerToken, code: code) },
                beforeReleasing: { sql in
                    try await sql.raw("DELETE FROM households WHERE id = \(bind: houseID)").run()
                }
            )

            XCTAssertEqual(joined.status, .gone, "a casa sumiu enquanto o join esperava: o convite morreu com ela")
            XCTAssertEqual(joined.error?.code, .inviteExpired)
            XCTAssertEqual(joined.error?.message, "Este convite expirou.")
            let joinerNow = try await Self.getCurrent(app: app, bearer: joiner.token)
            XCTAssertEqual(joinerNow.status, .forbidden, "ninguém fica numa casa apagada")
        }
    }

    /// INSERT direto pela conexão de teste do papel de runtime, já com o contexto da casa
    /// aplicado por `whileBlockingRequest`/`whileHoldingHouseholdLock`.
    private static func insertMembership(userID: UUID, householdID: UUID, on sql: any SQLDatabase) async throws {
        try await sql.raw("""
            INSERT INTO household_members (id, household_id, user_id, role, created_at)
            VALUES (\(bind: UUID()), \(bind: householdID), \(bind: userID), 'adulto', now())
            """).run()
    }
}
