@testable import App
import Fluent
import FluentSQL
import Foundation
import FridgeMagnetShared
import XCTVapor

/// Cobre os oito casos de `<behavior>` da Task 1 do plano 01-06 — convite por código CSPRNG,
/// validade de 7 dias, e a corrida de aceitação sob o cap de 10 membros.
final class InviteTests: XCTestCase {
    // MARK: Helpers de request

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

    private static func postInvite(
        app: Application,
        bearer: String?
    ) async throws -> (status: HTTPStatus, dto: InviteDTO?, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedDTO: InviteDTO?
        var capturedError: APIErrorResponse?

        try await app.testable().test(
            .POST, "/api/v1/households/current/invites",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                if let bearer {
                    req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                }
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status == .created {
                    capturedDTO = try res.content.decode(InviteDTO.self)
                } else {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedDTO, capturedError)
    }

    private static func getInvites(
        app: Application,
        bearer: String?
    ) async throws -> (status: HTTPStatus, dtos: [InviteDTO]?, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedDTOs: [InviteDTO]?
        var capturedError: APIErrorResponse?

        try await app.testable().test(
            .GET, "/api/v1/households/current/invites",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                if let bearer {
                    req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                }
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status == .ok {
                    capturedDTOs = try res.content.decode([InviteDTO].self)
                } else {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedDTOs, capturedError)
    }

    private static func postJoin(
        app: Application,
        bearer: String?,
        code: String
    ) async throws -> (status: HTTPStatus, dto: HouseholdDTO?, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedDTO: HouseholdDTO?
        var capturedError: APIErrorResponse?

        try await app.testable().test(
            .POST, "/api/v1/households/join",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                if let bearer {
                    req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                }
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

    /// Conta membros lendo `GET /api/v1/households/current` (via um bearer já membro da
    /// casa) em vez de consultar `household_members` diretamente pela conexão de runtime
    /// sem contexto — uma query direta em `app.db` sempre devolveria zero sob RLS forçada,
    /// sem `app.current_household_id` aplicado (fail-closed by design, não um bug do teste).
    private static func memberCount(app: Application, bearer: String) async throws -> Int {
        var captured: HouseholdDTO?
        try await app.testable().test(
            .GET, "/api/v1/households/current",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                captured = try res.content.decode(HouseholdDTO.self)
            }
        )
        return try XCTUnwrap(captured).memberCount
    }

    private static func makeUserAndToken(app: Application, displayName: String? = nil) async throws -> (id: UUID, token: String) {
        let user = try await TestSupport.createTestUser(app: app, displayName: displayName)
        let userID = try user.requireID()
        let token = try await TestSupport.makeAccessToken(app: app, userID: userID)
        return (userID, token)
    }

    /// Grava um convite direto pela conexão do dono — único jeito de ter um convite vencido
    /// ou revogado sem esperar 7 dias. Mesmo atalho de
    /// `testJoinWithExpiredInviteReturnsInviteExpired` (a tabela não tem FORCE, então o dono
    /// não passa pela policy).
    private static func insertInvite(
        app: Application,
        householdID: UUID,
        createdBy: UUID,
        code: String,
        expiresAt: Date,
        revokedAt: Date? = nil
    ) async throws {
        let invite = HouseholdInvite(
            householdID: householdID,
            code: code,
            createdByUserID: createdBy,
            expiresAt: expiresAt,
            revokedAt: revokedAt
        )
        try await invite.save(on: app.db(.owner))
    }

    private static func deleteInvites(app: Application, bearer: String) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .DELETE, "/api/v1/households/current/invites",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }

    private static func deleteMember(
        app: Application,
        bearer: String,
        memberID: UUID
    ) async throws -> (status: HTTPStatus, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedError: APIErrorResponse?
        try await app.testable().test(
            .DELETE, "/api/v1/households/current/members/\(memberID.uuidString)",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
                if res.status != .noContent {
                    capturedError = try? res.content.decode(APIErrorResponse.self)
                }
            }
        )
        return (capturedStatus, capturedError)
    }

    private static func memberID(app: Application, bearer: String, displayName: String) async throws -> UUID {
        var captured: [MemberDTO]?
        try await app.testable().test(
            .GET, "/api/v1/households/current/members",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                captured = try res.content.decode([MemberDTO].self)
            }
        )
        return try XCTUnwrap(captured?.first { $0.displayName == displayName }?.id)
    }

    /// Várias tentativas de `join` seguidas, uma depois da outra, para o teste de corrida:
    /// a primeira quase sempre chega antes do commit da remoção (200 idempotente) e as
    /// seguintes caem durante ou depois dele, que é onde o removido voltaria sem a revogação.
    private static func postJoinRepeatedly(
        app: Application,
        bearer: String,
        code: String,
        times: Int
    ) async throws -> [HTTPStatus] {
        var statuses: [HTTPStatus] = []
        for _ in 0..<times {
            statuses.append(try await postJoin(app: app, bearer: bearer, code: code).status)
        }
        return statuses
    }

    /// Mesmo pedido de `RoleEnforcementTests.patchMemberRole`, só com o que estes testes
    /// precisam: promover alguém a admin e ler o status.
    private static func promoteToAdmin(app: Application, bearer: String, memberID: UUID) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .PATCH, "/api/v1/households/current/members/\(memberID.uuidString)/role",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(UpdateMemberRoleRequest(role: .admin), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }

    /// Segunda pessoa admin da mesma casa: entra pelo código e é promovida pelo primeiro
    /// admin. Serve para provar que as duas revogações alcançam a casa inteira, não só os
    /// códigos de quem revoga (decisões do Joel de 29/11/2026, itens 6 e 7).
    private static func makeCoAdmin(
        app: Application,
        adminToken: String,
        code: String,
        displayName: String
    ) async throws -> (id: UUID, token: String) {
        let coAdmin = try await makeUserAndToken(app: app, displayName: displayName)
        let joined = try await postJoin(app: app, bearer: coAdmin.token, code: code)
        XCTAssertEqual(joined.status, .ok)
        let coAdminMemberID = try await memberID(app: app, bearer: adminToken, displayName: displayName)
        let promoted = try await promoteToAdmin(app: app, bearer: adminToken, memberID: coAdminMemberID)
        XCTAssertEqual(promoted, .ok)
        return coAdmin
    }

    // MARK: POST /api/v1/households/current/invites

    func testCreateInviteAsAdminReturnsSixCharacterCodeAndSevenDayExpiry() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)

            let before = Date()
            let result = try await Self.postInvite(app: app, bearer: admin.token)
            XCTAssertEqual(result.status, .created)

            let dto = try XCTUnwrap(result.dto)
            XCTAssertEqual(dto.code.count, 6)
            XCTAssertEqual(dto.url, "fridgemagnet://join/\(dto.code)")

            let expectedExpiry = before.addingTimeInterval(7 * 24 * 60 * 60)
            XCTAssertEqual(dto.expiresAt.timeIntervalSince(expectedExpiry), 0, accuracy: 5)
        }
    }

    // MARK: POST /api/v1/households/join

    func testSameInviteAcceptedByTwoDifferentPeopleWorksBothTimes() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)

            let first = try await Self.makeUserAndToken(app: app, displayName: "Primeira Pessoa")
            let firstJoin = try await Self.postJoin(app: app, bearer: first.token, code: code)
            XCTAssertEqual(firstJoin.status, .ok)
            XCTAssertEqual(firstJoin.dto?.myRole, .adulto)

            let second = try await Self.makeUserAndToken(app: app, displayName: "Segunda Pessoa")
            let secondJoin = try await Self.postJoin(app: app, bearer: second.token, code: code)
            XCTAssertEqual(secondJoin.status, .ok, "convite deve ser reutilizável dentro dos 7 dias (D-06)")
            XCTAssertEqual(secondJoin.dto?.myRole, .adulto)
            XCTAssertEqual(secondJoin.dto?.memberCount, 3)
        }
    }

    func testJoinWithExpiredInviteReturnsInviteExpired() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)

            let expiredInvite = HouseholdInvite(
                householdID: household.id,
                code: "EXPIRD",
                createdByUserID: admin.id,
                expiresAt: Date().addingTimeInterval(-3600)
            )
            try await expiredInvite.save(on: app.db(.owner))

            let joiner = try await Self.makeUserAndToken(app: app, displayName: "Atrasado")
            let result = try await Self.postJoin(app: app, bearer: joiner.token, code: "EXPIRD")
            XCTAssertEqual(result.error?.code, .inviteExpired)
        }
    }

    func testJoinWithUnknownCodeReturnsInviteInvalid() async throws {
        try await TestSupport.withApp { app in
            let joiner = try await Self.makeUserAndToken(app: app, displayName: "Curioso")
            let result = try await Self.postJoin(app: app, bearer: joiner.token, code: "ZZZZZZ")
            XCTAssertEqual(result.error?.code, .inviteInvalid)
        }
    }

    func testJoinWhenHouseholdAtCapacityReturnsHouseholdFull() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)

            // Admin já é o 1º membro — mais 9 chegam a 10 (o cap).
            for index in 0..<9 {
                let member = try await Self.makeUserAndToken(app: app, displayName: "Membro \(index)")
                let joined = try await Self.postJoin(app: app, bearer: member.token, code: code)
                XCTAssertEqual(joined.status, .ok)
            }

            let eleventh = try await Self.makeUserAndToken(app: app, displayName: "Excedente")
            let result = try await Self.postJoin(app: app, bearer: eleventh.token, code: code)
            XCTAssertEqual(result.status, .conflict)
            XCTAssertEqual(result.error?.code, .householdFull)
        }
    }

    /// Nomeado conforme a linha `01-04` do 01-VALIDATION.md — prova que o `SELECT ... FOR
    /// UPDATE` na linha da casa fecha a corrida do cap de 10 (T-06-02, 01-RESEARCH.md
    /// Pitfall 3): duas aceitações concorrentes com a casa em 9 membros produzem exatamente
    /// um sucesso e um `householdFull`, nunca 11 membros.
    func testJoinRejectsAtCapacity() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)

            // Admin já é o 1º membro — mais 8 chegam a 9, deixando exatamente uma vaga.
            for index in 0..<8 {
                let member = try await Self.makeUserAndToken(app: app, displayName: "Membro \(index)")
                let joined = try await Self.postJoin(app: app, bearer: member.token, code: code)
                XCTAssertEqual(joined.status, .ok)
            }

            let membersBeforeRace = try await Self.memberCount(app: app, bearer: admin.token)
            XCTAssertEqual(membersBeforeRace, 9)

            let candidateA = try await Self.makeUserAndToken(app: app, displayName: "Candidata A")
            let candidateB = try await Self.makeUserAndToken(app: app, displayName: "Candidato B")

            async let resultA = Self.postJoin(app: app, bearer: candidateA.token, code: code)
            async let resultB = Self.postJoin(app: app, bearer: candidateB.token, code: code)
            let (raceA, raceB) = try await (resultA, resultB)

            let statuses = [raceA.status, raceB.status]
            let successCount = statuses.filter { $0 == .ok }.count
            let conflictCount = statuses.filter { $0 == .conflict }.count
            XCTAssertEqual(successCount, 1, "uma corrida de 9→11 deve produzir exatamente um sucesso")
            XCTAssertEqual(conflictCount, 1, "e exatamente um householdFull, nunca dois sucessos")

            let errorCodes = [raceA.error?.code, raceB.error?.code].compactMap { $0 }
            XCTAssertEqual(errorCodes, [.householdFull])

            let finalCount = try await Self.memberCount(app: app, bearer: admin.token)
            XCTAssertEqual(finalCount, 10, "o cap de 10 nunca pode ser ultrapassado, mesmo sob corrida")
        }
    }

    func testJoinWithCodeOfExistingMemberReturnsOkWithoutDuplicateRow() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)

            // Admin reapresenta o próprio código de convite da própria casa.
            let result = try await Self.postJoin(app: app, bearer: admin.token, code: code)
            XCTAssertEqual(result.status, .ok)
            XCTAssertEqual(result.dto?.myRole, .admin, "reapresentar o código não pode mudar o papel de quem já é membro")
            XCTAssertEqual(
                result.dto?.memberCount, 1,
                "reapresentar um código já aceito não pode criar uma segunda linha em household_members"
            )
        }
    }

    // MARK: GET /api/v1/households/current/invites

    func testListInvitesReturnsOnlyLiveInvitesOfTheCurrentHousehold() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            let live = try await Self.postInvite(app: app, bearer: admin.token)
            let liveCode = try XCTUnwrap(live.dto?.code)

            try await Self.insertInvite(
                app: app, householdID: household.id, createdBy: admin.id,
                code: "VENCID", expiresAt: Date().addingTimeInterval(-60)
            )
            try await Self.insertInvite(
                app: app, householdID: household.id, createdBy: admin.id,
                code: "REVOGD", expiresAt: Date().addingTimeInterval(3600), revokedAt: Date()
            )

            let otherAdmin = try await Self.makeUserAndToken(app: app, displayName: "Admin da Outra Casa")
            _ = try await Self.postHousehold(app: app, bearer: otherAdmin.token, name: "Outra Casa")
            let foreign = try await Self.postInvite(app: app, bearer: otherAdmin.token)
            XCTAssertEqual(foreign.status, .created)

            let result = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(result.status, .ok)
            XCTAssertEqual(
                result.dtos?.map(\.code), [liveCode],
                "nem o vencido, nem o revogado, nem o convite da outra casa"
            )
        }
    }

    func testListInvitesIsEmptyWhenEveryInviteOfTheHouseholdExpired() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            try await Self.insertInvite(
                app: app, householdID: household.id, createdBy: admin.id,
                code: "VENCID", expiresAt: Date().addingTimeInterval(-60)
            )

            let result = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(result.status, .ok)
            XCTAssertEqual(
                result.dtos?.count, 0,
                "sem convite vivo a lista vem vazia — é o sinal para a folha gerar um novo"
            )
        }
    }

    /// Review Focus 3, sem o filtro do handler: `household_invites` é a única tabela com RLS
    /// sem `FORCE`, e os testes por HTTP passam pelo `.filter(\.$household.$id == ...)` de
    /// `listInvites` e de `revokeLiveInvites`, que esconderia uma policy quebrada. Aqui o
    /// papel de runtime, com o contexto da casa A, consulta e atualiza a tabela direto.
    func testInvitePolicyAloneKeepsEachHouseholdOutOfTheOthersInvites() async throws {
        try await TestSupport.withApp { app in
            let adminA = try await Self.makeUserAndToken(app: app, displayName: "Admin A")
            let casaA = try await Self.postHousehold(app: app, bearer: adminA.token, name: "Casa A")
            let inviteA = try await Self.postInvite(app: app, bearer: adminA.token)
            let codeA = try XCTUnwrap(inviteA.dto?.code)
            let adminB = try await Self.makeUserAndToken(app: app, displayName: "Admin B")
            let casaB = try await Self.postHousehold(app: app, bearer: adminB.token, name: "Casa B")
            let inviteB = try await Self.postInvite(app: app, bearer: adminB.token)
            let codeB = try XCTUnwrap(inviteB.dto?.code)

            let seenFromA = try await TestSupport.withAppRoleConnection(app: app, householdID: casaA.id) { sql in
                let foreign = try await sql.raw("""
                    SELECT code FROM household_invites WHERE household_id = \(bind: casaB.id)
                    """).all()
                XCTAssertEqual(foreign.count, 0, "o convite da casa B não aparece nem pedido pelo id da casa")
                try await sql.raw("UPDATE household_invites SET revoked_at = now()").run()
                return try await sql.raw("SELECT code FROM household_invites").all()
                    .map { try $0.decode(column: "code", as: String.self) }
            }
            XCTAssertEqual(seenFromA, [codeA], "sem WHERE, a casa A só enxerga o próprio convite")

            // Conferido pela conexão do dono, que não passa pela policy desta tabela.
            let afterUpdate = try await HouseholdInvite.query(on: app.db(.owner))
                .filter(\.$code ~~ [codeA, codeB])
                .all()
            let revokedByCode = Dictionary(uniqueKeysWithValues: afterUpdate.map { ($0.code, $0.revokedAt != nil) })
            XCTAssertEqual(revokedByCode[codeA], true, "o UPDATE sem WHERE rodou na casa A")
            XCTAssertEqual(revokedByCode[codeB], false, "e não alcançou o convite da casa B")
        }
    }

    // MARK: Revogação (A6)

    func testRemovedMemberCannotRejoinWithTheSameCode() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let adult = try await Self.makeUserAndToken(app: app, displayName: "Adulto")
            let joined = try await Self.postJoin(app: app, bearer: adult.token, code: code)
            XCTAssertEqual(joined.status, .ok)

            let adultMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Adulto")
            let removal = try await Self.deleteMember(app: app, bearer: admin.token, memberID: adultMemberID)
            XCTAssertEqual(removal.status, .noContent)

            let rejoin = try await Self.postJoin(app: app, bearer: adult.token, code: code)
            XCTAssertEqual(rejoin.status, .gone)
            XCTAssertEqual(rejoin.error?.code, .inviteExpired)
            let count = try await Self.memberCount(app: app, bearer: admin.token)
            XCTAssertEqual(count, 1, "o removido não volta pela mesma porta")
        }
    }

    /// Decisão do Joel de 29/11/2026 (item 6): remover alguém revoga todos os convites vivos
    /// da casa, inclusive o que outro admin acabou de criar para outra pessoa.
    func testRemovingMemberRevokesEveryLiveInviteOfTheHousehold() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let first = try await Self.postInvite(app: app, bearer: admin.token)
            let firstCode = try XCTUnwrap(first.dto?.code)
            let second = try await Self.postInvite(app: app, bearer: admin.token)
            let secondCode = try XCTUnwrap(second.dto?.code)
            let coAdmin = try await Self.makeCoAdmin(
                app: app, adminToken: admin.token, code: firstCode, displayName: "Coadmin"
            )
            let fromCoAdmin = try await Self.postInvite(app: app, bearer: coAdmin.token)
            let coAdminCode = try XCTUnwrap(fromCoAdmin.dto?.code)
            let adult = try await Self.makeUserAndToken(app: app, displayName: "Adulto")
            let joined = try await Self.postJoin(app: app, bearer: adult.token, code: firstCode)
            XCTAssertEqual(joined.status, .ok)

            let adultMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Adulto")
            let removal = try await Self.deleteMember(app: app, bearer: admin.token, memberID: adultMemberID)
            XCTAssertEqual(removal.status, .noContent)

            let listed = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(listed.dtos?.count, 0)
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            for code in [firstCode, secondCode, coAdminCode] {
                let late = try await Self.postJoin(app: app, bearer: newcomer.token, code: code)
                XCTAssertEqual(late.error?.code, .inviteExpired, "todo código vivo da casa cai junto com a remoção, de qualquer admin")
            }
            let count = try await Self.memberCount(app: app, bearer: admin.token)
            XCTAssertEqual(count, 2, "ficam só Admin e Coadmin")
        }
    }

    /// Decisão do Joel de 29/11/2026 (item 7): "Gerar novo código" revoga todos os códigos
    /// vivos da casa, não só os criados por quem toca o botão.
    func testRevokingInvitesAlsoDropsCodesCreatedByAnotherAdmin() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let fromAdmin = try await Self.postInvite(app: app, bearer: admin.token)
            let adminCode = try XCTUnwrap(fromAdmin.dto?.code)
            let coAdmin = try await Self.makeCoAdmin(
                app: app, adminToken: admin.token, code: adminCode, displayName: "Coadmin"
            )
            let fromCoAdmin = try await Self.postInvite(app: app, bearer: coAdmin.token)
            let coAdminCode = try XCTUnwrap(fromCoAdmin.dto?.code)

            let revoked = try await Self.deleteInvites(app: app, bearer: admin.token)
            XCTAssertEqual(revoked, .noContent)

            let listedByCoAdmin = try await Self.getInvites(app: app, bearer: coAdmin.token)
            XCTAssertEqual(listedByCoAdmin.dtos?.count, 0, "o código do outro admin também saiu da lista")
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            for code in [adminCode, coAdminCode] {
                let attempt = try await Self.postJoin(app: app, bearer: newcomer.token, code: code)
                XCTAssertEqual(attempt.error?.code, .inviteExpired, "nenhum filtro por quem criou o convite")
            }
        }
    }

    func testFailedRemovalKeepsInvitesAlive() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)

            let adminMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Admin")
            let selfRemoval = try await Self.deleteMember(app: app, bearer: admin.token, memberID: adminMemberID)
            XCTAssertEqual(selfRemoval.status, .conflict)
            XCTAssertEqual(selfRemoval.error?.code, .cannotRemoveSelf)
            let unknownRemoval = try await Self.deleteMember(app: app, bearer: admin.token, memberID: UUID())
            XCTAssertEqual(unknownRemoval.status, .notFound)

            let listed = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(listed.dtos?.map(\.code), [code], "remoção recusada não revoga nada")
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            let joined = try await Self.postJoin(app: app, bearer: newcomer.token, code: code)
            XCTAssertEqual(joined.status, .ok)
        }
    }

    func testAdminRevokesInvitesAndOnlyTheNewCodeWorks() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let old = try await Self.postInvite(app: app, bearer: admin.token)
            let oldCode = try XCTUnwrap(old.dto?.code)

            let revoked = try await Self.deleteInvites(app: app, bearer: admin.token)
            XCTAssertEqual(revoked, .noContent)
            let listed = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(listed.dtos?.count, 0)

            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            let withOld = try await Self.postJoin(app: app, bearer: newcomer.token, code: oldCode)
            XCTAssertEqual(withOld.error?.code, .inviteExpired)

            let fresh = try await Self.postInvite(app: app, bearer: admin.token)
            let freshCode = try XCTUnwrap(fresh.dto?.code)
            XCTAssertNotEqual(freshCode, oldCode)
            let withFresh = try await Self.postJoin(app: app, bearer: newcomer.token, code: freshCode)
            XCTAssertEqual(withFresh.status, .ok)
        }
    }

    func testRevokingWithoutLiveInviteIsIdempotent() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let first = try await Self.deleteInvites(app: app, bearer: admin.token)
            let second = try await Self.deleteInvites(app: app, bearer: admin.token)
            XCTAssertEqual(first, .noContent)
            XCTAssertEqual(second, .noContent)
        }
    }

    func testNonAdminCannotRevokeInvites() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let adult = try await Self.makeUserAndToken(app: app, displayName: "Adulto")
            let joined = try await Self.postJoin(app: app, bearer: adult.token, code: code)
            XCTAssertEqual(joined.status, .ok)

            let attempt = try await Self.deleteInvites(app: app, bearer: adult.token)
            XCTAssertEqual(attempt, .forbidden)
            let listed = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(listed.dtos?.map(\.code), [code])
        }
    }

    func testRevokingInvitesNeverTouchesAnotherHousehold() async throws {
        try await TestSupport.withApp { app in
            let adminA = try await Self.makeUserAndToken(app: app, displayName: "Admin A")
            _ = try await Self.postHousehold(app: app, bearer: adminA.token, name: "Casa A")
            _ = try await Self.postInvite(app: app, bearer: adminA.token)
            let adminB = try await Self.makeUserAndToken(app: app, displayName: "Admin B")
            _ = try await Self.postHousehold(app: app, bearer: adminB.token, name: "Casa B")
            let inviteB = try await Self.postInvite(app: app, bearer: adminB.token)
            let codeB = try XCTUnwrap(inviteB.dto?.code)

            let revoked = try await Self.deleteInvites(app: app, bearer: adminA.token)
            XCTAssertEqual(revoked, .noContent)

            let listedB = try await Self.getInvites(app: app, bearer: adminB.token)
            XCTAssertEqual(listedB.dtos?.map(\.code), [codeB])
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            let joined = try await Self.postJoin(app: app, bearer: newcomer.token, code: codeB)
            XCTAssertEqual(joined.status, .ok)
        }
    }

    /// Mesmo molde de `testJoinRejectsAtCapacity` e de
    /// `MembershipTests.testConcurrentLastTwoAdminsLeavingLeavesExactlyOneAdmin`: remoção e
    /// rejoin do removido em paralelo, repetidos algumas vezes para dar chance à janela entre
    /// a primeira leitura do convite no `join` e o lock da casa. O removido tenta voltar
    /// quatro vezes seguidas enquanto a remoção corre: uma tentativa só chegava sempre antes
    /// do commit e o teste passava até sem revogação. Qualquer que seja a ordem, o removido
    /// nunca termina na casa: ou o `join` viu a linha dele antes do commit da remoção (200
    /// sem inserir), ou viu a revogação na primeira ou na segunda leitura (410).
    func testRemovedMemberRacingToRejoinNeverEndsUpInTheHousehold() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)

            for round in 0..<5 {
                let invite = try await Self.postInvite(app: app, bearer: admin.token)
                let code = try XCTUnwrap(invite.dto?.code)
                let displayName = "Removido \(round)"
                let removed = try await Self.makeUserAndToken(app: app, displayName: displayName)
                let joined = try await Self.postJoin(app: app, bearer: removed.token, code: code)
                XCTAssertEqual(joined.status, .ok)
                let removedMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: displayName)

                async let removal = Self.deleteMember(app: app, bearer: admin.token, memberID: removedMemberID)
                async let rejoins = Self.postJoinRepeatedly(
                    app: app, bearer: removed.token, code: code, times: 4
                )
                let (removalResult, rejoinStatuses) = try await (removal, rejoins)

                XCTAssertEqual(removalResult.status, .noContent, "rodada \(round)")
                XCTAssertTrue(
                    rejoinStatuses.allSatisfy { [HTTPStatus.ok, .gone].contains($0) },
                    "rodada \(round): o rejoin só pode ser o 200 idempotente de antes da remoção ou 410, veio \(rejoinStatuses)"
                )
                let count = try await Self.memberCount(app: app, bearer: admin.token)
                XCTAssertEqual(count, 1, "rodada \(round): o removido nunca volta, nem em corrida com a remoção")
            }
        }
    }

    /// Quarto caminho (Review Focus 1): remoção de um coadmin e `POST /invites` do próprio
    /// removido em paralelo. Qualquer que seja a ordem, o removido nunca sai com um código
    /// vivo: ou o INSERT dele foi confirmado antes de a remoção pegar o lock da casa, e a
    /// revogação o alcança (410 depois), ou `createInvite` esperou o lock, releu o papel e
    /// respondeu 403 sem gravar, ou o middleware já não o achou na casa (403). Mesma ressalva
    /// de janela curta do teste acima: é guarda de regressão, a ordem se confere no código.
    func testRemovedAdminRacingToCreateInviteNeverGetsALiveCode() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            _ = try await Self.postHousehold(app: app, bearer: admin.token)
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")

            for round in 0..<5 {
                let invite = try await Self.postInvite(app: app, bearer: admin.token)
                let code = try XCTUnwrap(invite.dto?.code)
                let displayName = "Coadmin \(round)"
                let coAdmin = try await Self.makeCoAdmin(
                    app: app, adminToken: admin.token, code: code, displayName: displayName
                )
                let coAdminMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: displayName)

                async let removal = Self.deleteMember(app: app, bearer: admin.token, memberID: coAdminMemberID)
                async let creation = Self.postInvite(app: app, bearer: coAdmin.token)
                let (removalResult, creationResult) = try await (removal, creation)

                XCTAssertEqual(removalResult.status, .noContent, "rodada \(round)")
                XCTAssertTrue(
                    [HTTPStatus.created, .forbidden].contains(creationResult.status),
                    "rodada \(round): ou criou antes da remoção, ou foi recusado"
                )
                if let leakedCode = creationResult.dto?.code {
                    let attempt = try await Self.postJoin(app: app, bearer: newcomer.token, code: leakedCode)
                    XCTAssertEqual(
                        attempt.error?.code, .inviteExpired,
                        "rodada \(round): código criado pelo removido antes da remoção cai junto com ela"
                    )
                }
                let listed = try await Self.getInvites(app: app, bearer: admin.token)
                XCTAssertEqual(listed.dtos?.count, 0, "rodada \(round): nenhum código vivo sobra na casa")
                let count = try await Self.memberCount(app: app, bearer: admin.token)
                XCTAssertEqual(count, 1, "rodada \(round): só o Admin fica")
            }
        }
    }

    /// Ramo da segunda leitura do convite em `join`, com ordem fixa: quem nunca foi membro
    /// passa pela primeira leitura (código válido) e pela checagem de membro, e fica parado na
    /// trava da casa; enquanto isso os convites são revogados e confirmados. Sem a segunda
    /// leitura, o `join` conta e insere depois do commit da revogação.
    func testJoinWaitingOnTheHouseholdLockSeesTheRevocationConfirmedMeanwhile() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let newcomer = try await Self.makeUserAndToken(app: app, displayName: "Recém-chegada")
            let householdID = household.id
            let newcomerToken = newcomer.token

            let joined = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: householdID,
                blockedRequest: { try await Self.postJoin(app: app, bearer: newcomerToken, code: code) },
                beforeReleasing: { sql in
                    try await sql.raw("""
                        UPDATE household_invites SET revoked_at = now()
                        WHERE household_id = \(bind: householdID) AND revoked_at IS NULL
                        """).run()
                }
            )

            XCTAssertEqual(joined.status, .gone)
            XCTAssertEqual(joined.error?.code, .inviteExpired)
            let count = try await Self.memberCount(app: app, bearer: admin.token)
            XCTAssertEqual(count, 1, "o join que esperou a trava não insere com o código já revogado")
        }
    }

    /// Ramo da releitura do papel em `createInvite`, com ordem fixa: o pedido do coadmin passou
    /// pelo middleware (que o leu como admin) e fica parado na trava da casa; enquanto isso a
    /// filiação dele é apagada e confirmada. Sem a releitura, o INSERT rodaria depois do commit
    /// e ele sairia com um código vivo que a revogação da remoção não alcançou.
    func testCreateInviteWaitingOnTheHouseholdLockRereadsTheRequesterMembership() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let coAdmin = try await Self.makeCoAdmin(
                app: app, adminToken: admin.token, code: code, displayName: "Coadmin"
            )
            let householdID = household.id
            let coAdminID = coAdmin.id
            let coAdminToken = coAdmin.token

            let created = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: householdID,
                blockedRequest: { try await Self.postInvite(app: app, bearer: coAdminToken) },
                beforeReleasing: { sql in
                    try await sql.raw("""
                        DELETE FROM household_members
                        WHERE household_id = \(bind: householdID) AND user_id = \(bind: coAdminID)
                        """).run()
                }
            )

            XCTAssertEqual(created.status, .forbidden)
            XCTAssertEqual(created.error?.code, .forbidden)
            XCTAssertNil(created.dto)
            let fromCoAdmin = try await HouseholdInvite.query(on: app.db(.owner))
                .filter(\.$household.$id == householdID)
                .filter(\.$createdBy.$id == coAdminID)
                .count()
            XCTAssertEqual(fromCoAdmin, 0, "quem deixou de ser membro enquanto esperava a trava não grava convite")
        }
    }

    // MARK: Papel de quem pede relido sob a trava (revogar, trocar papel, remover)

    /// O coadmin pede para revogar os convites, passa pelo middleware como admin e para na
    /// trava; enquanto espera, é rebaixado. Já com a trava, o papel é relido: 403, e o código
    /// do admin continua vivo.
    func testRevokeInvitesWaitingOnTheHouseholdLockRereadsTheRequesterRole() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let coAdmin = try await Self.makeCoAdmin(app: app, adminToken: admin.token, code: code, displayName: "Coadmin")
            let householdID = household.id
            let coAdminID = coAdmin.id
            let coAdminToken = coAdmin.token

            let revoked = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: householdID,
                blockedRequest: { try await Self.deleteInvites(app: app, bearer: coAdminToken) },
                beforeReleasing: { sql in
                    try await Self.demoteToAdulto(userID: coAdminID, householdID: householdID, on: sql)
                }
            )

            XCTAssertEqual(revoked, .forbidden, "rebaixado enquanto esperava a trava não revoga nada")
            let live = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(live.dtos?.map(\.code), [code], "o código do admin continua valendo")
        }
    }

    /// O coadmin pede para promover a Bia, para na trava e, enquanto espera, é removido da
    /// casa. Já com a trava, o papel de quem pede é relido: 403, e a Bia continua adulta.
    func testUpdateMemberRoleWaitingOnTheHouseholdLockRereadsTheRequesterRole() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let coAdmin = try await Self.makeCoAdmin(app: app, adminToken: admin.token, code: code, displayName: "Coadmin")
            let bia = try await Self.makeUserAndToken(app: app, displayName: "Bia")
            let joined = try await Self.postJoin(app: app, bearer: bia.token, code: code)
            XCTAssertEqual(joined.status, .ok)
            let biaMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Bia")
            let householdID = household.id
            let coAdminID = coAdmin.id
            let coAdminToken = coAdmin.token

            let promoted = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: householdID,
                blockedRequest: { try await Self.promoteToAdmin(app: app, bearer: coAdminToken, memberID: biaMemberID) },
                beforeReleasing: { sql in
                    try await sql.raw("""
                        DELETE FROM household_members
                        WHERE household_id = \(bind: householdID) AND user_id = \(bind: coAdminID)
                        """).run()
                }
            )

            XCTAssertEqual(promoted, .forbidden, "removido enquanto esperava a trava não troca papel de ninguém")
            let biaRole = try await Self.memberRole(app: app, bearer: admin.token, displayName: "Bia")
            XCTAssertEqual(biaRole, .adulto)
        }
    }

    /// O coadmin pede para remover a Bia, para na trava e, enquanto espera, é rebaixado. Já com
    /// a trava, o papel é relido: 403, a Bia continua na casa e o código não é revogado.
    func testRemoveMemberWaitingOnTheHouseholdLockRereadsTheRequesterRole() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let household = try await Self.postHousehold(app: app, bearer: admin.token)
            let invite = try await Self.postInvite(app: app, bearer: admin.token)
            let code = try XCTUnwrap(invite.dto?.code)
            let coAdmin = try await Self.makeCoAdmin(app: app, adminToken: admin.token, code: code, displayName: "Coadmin")
            let bia = try await Self.makeUserAndToken(app: app, displayName: "Bia")
            let joined = try await Self.postJoin(app: app, bearer: bia.token, code: code)
            XCTAssertEqual(joined.status, .ok)
            let biaMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Bia")
            let householdID = household.id
            let coAdminID = coAdmin.id
            let coAdminToken = coAdmin.token

            let removed = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: householdID,
                blockedRequest: { try await Self.deleteMember(app: app, bearer: coAdminToken, memberID: biaMemberID) },
                beforeReleasing: { sql in
                    try await Self.demoteToAdulto(userID: coAdminID, householdID: householdID, on: sql)
                }
            )

            XCTAssertEqual(removed.status, .forbidden, "rebaixado enquanto esperava a trava não remove ninguém")
            XCTAssertEqual(removed.error?.code, .forbidden)
            let count = try await Self.memberCount(app: app, bearer: admin.token)
            XCTAssertEqual(count, 3, "a Bia continua na casa")
            let live = try await Self.getInvites(app: app, bearer: admin.token)
            XCTAssertEqual(live.dtos?.map(\.code), [code], "a remoção recusada não revoga o código")
        }
    }

    // MARK: Casa apagada enquanto a rota admin esperava a trava

    /// A admin pede, no Mac, um convite novo (ou revogar os códigos, trocar um papel, remover
    /// alguém); o pedido passa pelo middleware e para na trava da casa. Enquanto espera, a casa
    /// é apagada (no iPhone, por exemplo). A trava volta nula: a resposta é o mesmo 403 do
    /// middleware para quem não tem casa, nunca 500. Uma casa nova para cada rota.
    func testAdminRoutesWaitingOnTheHouseholdLockWhenHouseholdIsDeletedGetForbidden() async throws {
        try await TestSupport.withApp { app in
            let routes: [(name: String, request: @Sendable (String, UUID) async throws -> HTTPStatus)] = [
                ("createInvite", { token, _ in try await Self.postInvite(app: app, bearer: token).status }),
                ("revokeInvites", { token, _ in try await Self.deleteInvites(app: app, bearer: token) }),
                ("updateMemberRole", { token, memberID in try await Self.promoteToAdmin(app: app, bearer: token, memberID: memberID) }),
                ("removeMember", { token, memberID in try await Self.deleteMember(app: app, bearer: token, memberID: memberID).status }),
            ]
            for route in routes {
                let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin \(route.name)")
                let household = try await Self.postHousehold(app: app, bearer: admin.token)
                let invite = try await Self.postInvite(app: app, bearer: admin.token)
                let code = try XCTUnwrap(invite.dto?.code)
                let bia = try await Self.makeUserAndToken(app: app, displayName: "Bia \(route.name)")
                let joined = try await Self.postJoin(app: app, bearer: bia.token, code: code)
                XCTAssertEqual(joined.status, .ok)
                let biaMemberID = try await Self.memberID(app: app, bearer: admin.token, displayName: "Bia \(route.name)")
                let householdID = household.id
                let adminToken = admin.token
                let request = route.request

                let status = try await TestSupport.whileHoldingHouseholdLock(
                    app: app,
                    householdID: householdID,
                    blockedRequest: { try await request(adminToken, biaMemberID) },
                    beforeReleasing: { sql in
                        try await sql.raw("DELETE FROM households WHERE id = \(bind: householdID)").run()
                    }
                )

                XCTAssertEqual(status, .forbidden, "\(route.name): casa apagada enquanto esperava a trava é 403, nunca 500")
                let invites = try await HouseholdInvite.query(on: app.db(.owner))
                    .filter(\.$household.$id == householdID)
                    .count()
                XCTAssertEqual(invites, 0, "\(route.name): nada é gravado numa casa que já não existe")
            }
        }
    }

    /// UPDATE direto pela conexão de teste do papel de runtime, já com o contexto da casa
    /// aplicado por `whileHoldingHouseholdLock`.
    private static func demoteToAdulto(userID: UUID, householdID: UUID, on sql: any SQLDatabase) async throws {
        try await sql.raw("""
            UPDATE household_members SET role = 'adulto'
            WHERE household_id = \(bind: householdID) AND user_id = \(bind: userID)
            """).run()
    }

    private static func memberRole(app: Application, bearer: String, displayName: String) async throws -> MemberRole? {
        var captured: [MemberDTO]?
        try await app.testable().test(
            .GET, "/api/v1/households/current/members",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                captured = try res.content.decode([MemberDTO].self)
            }
        )
        return captured?.first { $0.displayName == displayName }?.role
    }

    // MARK: InviteCodeGenerator — alfabeto sem ambiguidade (unit, sem Application)

    func testInviteCodeGeneratorNeverProducesAmbiguousCharactersAndRarelyRepeats() {
        let ambiguousCharacters: Set<Character> = ["0", "O", "1", "I", "L"]
        var generatedCodes: Set<String> = []

        for _ in 0..<200 {
            let code = InviteCodeGenerator.generate()
            XCTAssertEqual(code.count, 6)
            XCTAssertTrue(
                code.allSatisfy { !ambiguousCharacters.contains($0) },
                "código \(code) contém um caractere ambíguo"
            )
            generatedCodes.insert(code)
        }

        XCTAssertEqual(generatedCodes.count, 200, "200 códigos de 31^6 possibilidades não devem colidir entre si")
    }
}
