@testable import App
import Fluent
import FluentSQL
import Foundation
import FridgeMagnetShared
import XCTVapor

/// A8 — o último membro consegue sair, e essa saída apaga a casa com tudo o que há nela,
/// fotos inclusive, só depois de uma confirmação explícita que nomeia a casa (decisão do Joel
/// de 29/11/2026, item 2). A confirmação nunca apaga casa com outros membros nem casa diferente
/// da que ela nomeia, e uma falha do armazenamento deixa todas as linhas do banco no lugar.
final class HouseholdDeletionTests: XCTestCase {
    // MARK: Helpers de request (mesmo molde de `MembershipTests` e `RecadoPhotoTests`)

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
    ) async throws -> HouseholdDTO {
        var captured: HouseholdDTO?
        try await app.testable().test(
            .POST, "/api/v1/households",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(CreateHouseholdRequest(name: name), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .created)
                captured = try? res.content.decode(HouseholdDTO.self)
            }
        )
        return try XCTUnwrap(captured)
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
                    capturedDTO = try? res.content.decode(HouseholdDTO.self)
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
                    capturedDTO = try? res.content.decode(HouseholdDTO.self)
                }
            }
        )
        return (capturedStatus, capturedDTO)
    }

    /// `DELETE .../membership`. `nil` manda sem corpo (a saída comum, ou um app antigo); um id
    /// manda `LeaveHouseholdRequest` com a casa confirmada no diálogo.
    private static func leave(
        app: Application,
        bearer: String,
        confirmingDeletionOf householdID: UUID?
    ) async throws -> (status: HTTPStatus, error: APIErrorResponse?) {
        var capturedStatus: HTTPStatus = .internalServerError
        var capturedError: APIErrorResponse?
        try await app.testable().test(
            .DELETE, "/api/v1/households/current/membership",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                if let householdID {
                    try req.content.encode(LeaveHouseholdRequest(confirmsDeletionOfHouseholdID: householdID), as: .json)
                }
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

    /// Corpo JSON livre, para os casos malformados que `LeaveHouseholdRequest` não deixa montar.
    private static func leaveWithRawBody(
        app: Application,
        bearer: String,
        json: [String: String]
    ) async throws -> HTTPStatus {
        var capturedStatus: HTTPStatus = .internalServerError
        try await app.testable().test(
            .DELETE, "/api/v1/households/current/membership",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(json, as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                capturedStatus = res.status
            }
        )
        return capturedStatus
    }

    private static func postRecado(
        app: Application,
        bearer: String,
        request: CreateRecadoRequest
    ) async throws -> RecadoDTO {
        var captured: RecadoDTO?
        try await app.testable().test(
            .POST, "/api/v1/recados",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(request, as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .created)
                captured = try? res.content.decode(RecadoDTO.self)
            }
        )
        return try XCTUnwrap(captured)
    }

    private static func postComment(
        app: Application,
        bearer: String,
        recadoID: UUID,
        text: String,
        mentionedUserIDs: [UUID]
    ) async throws {
        try await app.testable().test(
            .POST, "/api/v1/recados/\(recadoID.uuidString)/comments",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(CreateCommentRequest(text: text, mentionedUserIDs: mentionedUserIDs), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .created)
            }
        )
    }

    private static func putReaction(
        app: Application,
        bearer: String,
        recadoID: UUID,
        kind: ReactionKind
    ) async throws {
        try await app.testable().test(
            .PUT, "/api/v1/recados/\(recadoID.uuidString)/reactions",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(SetReactionRequest(kind: kind), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
            }
        )
    }

    private static func postDevice(app: Application, bearer: String, apnsToken: String) async throws {
        try await app.testable().test(
            .POST, "/api/v1/devices",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(
                    DeviceRegistrationRequest(apnsToken: apnsToken, platform: .ios, environment: .sandbox),
                    as: .json
                )
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .created)
            }
        )
    }

    /// Presign + `markUploaded` no duplo + confirm, igual a `RecadoPhotoTests.uploadAndConfirmPhotos`.
    /// Devolve as chaves confirmadas.
    private static func uploadPhotos(
        app: Application,
        bearer: String,
        recadoID: UUID,
        fake: FakeObjectStorageClient,
        count: Int
    ) async throws -> [String] {
        let slots = (0..<count).map { _ in PhotoUploadSlotRequest(contentType: "image/jpeg", byteSize: 1_000) }
        var presigned: PresignPhotoUploadResponse?
        try await app.testable().test(
            .POST, "/api/v1/recados/\(recadoID.uuidString)/photos/presign",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(PresignPhotoUploadRequest(slots: slots), as: .json)
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .ok)
                presigned = try? res.content.decode(PresignPhotoUploadResponse.self)
            }
        )
        let uploads = try XCTUnwrap(presigned?.uploads)
        for upload in uploads {
            await fake.markUploaded(key: upload.objectKey)
        }
        let keys = uploads.map(\.objectKey)
        try await app.testable().test(
            .POST, "/api/v1/recados/\(recadoID.uuidString)/photos/confirm",
            beforeRequest: { (req: inout XCTHTTPRequest) async throws in
                req.headers.bearerAuthorization = BearerAuthorization(token: bearer)
                try req.content.encode(
                    ConfirmPhotoUploadRequest(photos: keys.map { ConfirmPhotoUploadItem(objectKey: $0, capturedAt: nil) }),
                    as: .json
                )
            },
            afterResponse: { (res: XCTHTTPResponse) async throws in
                XCTAssertEqual(res.status, .created)
            }
        )
        return keys
    }

    /// Linhas de `table` daquela casa, lidas pelo papel de runtime com o contexto da casa (a
    /// mesma RLS das rotas). `households` filtra por `id`; as demais, por `household_id`.
    private static func rowCount(app: Application, table: String, householdID: UUID) async throws -> Int {
        let column = table == "households" ? "id" : "household_id"
        return try await TestSupport.withAppRoleConnection(app: app, householdID: householdID) { sql in
            let row = try await sql.raw(
                "SELECT count(*) AS n FROM \(unsafeRaw: table) WHERE \(unsafeRaw: column) = \(bind: householdID)"
            ).first()
            return try row?.decode(column: "n", as: Int.self) ?? -1
        }
    }

    private static let householdTables = [
        "households", "household_members", "household_invites", "device_tokens",
        "recados", "recado_photos", "recado_comments", "recado_reactions", "recado_mentions",
    ]

    /// A lista acima é conferida contra o esquema real: toda tabela com `household_id` tem de
    /// estar nela, e toda chave estrangeira para `households` tem de ser em cascata. Uma
    /// tabela nova com dado da casa faz este teste falhar até entrar na lista (e na
    /// contagem), em vez de escapar dele. Lido pelo dono, que enxerga o catálogo inteiro.
    private static func assertHouseholdTablesMatchSchema(app: Application) async throws {
        let sql = try XCTUnwrap(app.db(.owner) as? any SQLDatabase)
        let columnRows = try await sql.raw("""
            SELECT table_name AS t FROM information_schema.columns
            WHERE table_schema = 'public' AND column_name = 'household_id'
            """).all()
        let withHouseholdID = Set(try columnRows.map { try $0.decode(column: "t", as: String.self) })
        XCTAssertEqual(
            withHouseholdID.union(["households"]), Set(Self.householdTables),
            "tabela com household_id fora da lista: acrescente-a e confira a cascata"
        )

        let foreignKeyRows = try await sql.raw("""
            SELECT conrelid::regclass::text AS t, confdeltype::text AS action FROM pg_constraint
            WHERE contype = 'f' AND confrelid = 'households'::regclass
            """).all()
        let notCascading = try foreignKeyRows
            .filter { try $0.decode(column: "action", as: String.self) != "c" }
            .map { try $0.decode(column: "t", as: String.self) }
        XCTAssertEqual(notCascading, [], "toda referência a households é ON DELETE CASCADE")
        let referencing = Set(try foreignKeyRows.map { try $0.decode(column: "t", as: String.self) })
        XCTAssertEqual(referencing, withHouseholdID, "cada household_id é chave estrangeira para households")
    }

    // MARK: Testes

    func testSoleMemberLeavingWithoutConfirmationKeepsHousehold() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)

            let withoutBody = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: nil)

            XCTAssertEqual(withoutBody.status, .conflict)
            XCTAssertEqual(withoutBody.error?.code, .householdDeletionNotConfirmed)
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, house.id, "sem confirmação explícita, nada é apagado")
        }
    }

    /// A confirmação nomeia a casa que a pessoa viu no diálogo. Cenário real: a aba Casa do Mac
    /// ficou parada mostrando a casa 1; no iPhone a pessoa apagou a casa 1 e criou a casa 2. A
    /// confirmação vinda do Mac, com o id da casa 1, não pode apagar a casa 2.
    func testConfirmationForAnotherHouseholdDeletesNothing() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let first = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa 1")
            let deleted = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: first.id)
            XCTAssertEqual(deleted.status, .noContent)
            let second = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa 2")
            _ = try await Self.postRecado(app: app, bearer: ana.token, request: CreateRecadoRequest(text: "recado da casa 2"))

            let stale = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: first.id)

            XCTAssertEqual(stale.status, .conflict)
            XCTAssertEqual(stale.error?.code, .householdDeletionNotConfirmed, "o app recarrega e mostra a casa de agora")
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, second.id, "a casa 2, que a pessoa não viu no diálogo, fica")
            let recados = try await Self.rowCount(app: app, table: "recados", householdID: second.id)
            XCTAssertEqual(recados, 1, "nada da casa 2 é apagado")
        }
    }

    /// A mesma tela parada, agora com a casa atual cheia: a Bia apagou a casa dela no iPhone e
    /// entrou como adulta na casa da Ana; o Mac, parado no diálogo de apagar a casa antiga,
    /// manda a confirmação com o id dela. A confirmação nomeia outra casa: 409, nada é apagado e
    /// a Bia não é tirada da casa em que está, que ela nunca pediu para deixar.
    func testConfirmationForAnotherHouseholdNeverTakesMemberOutOfCurrentHousehold() async throws {
        try await TestSupport.withApp { app in
            let bia = try await Self.makeUserAndToken(app: app, displayName: "Bia")
            let old = try await Self.postHousehold(app: app, bearer: bia.token, name: "Casa antiga")
            let deleted = try await Self.leave(app: app, bearer: bia.token, confirmingDeletionOf: old.id)
            XCTAssertEqual(deleted.status, .noContent)
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa da Ana")
            let code = try await Self.postInvite(app: app, bearer: ana.token)
            let joined = try await Self.postJoin(app: app, bearer: bia.token, code: code)
            XCTAssertEqual(joined.status, .ok)
            XCTAssertEqual(joined.dto?.myRole, .adulto)
            try await Self.postDevice(app: app, bearer: bia.token, apnsToken: "device-token-bia-casa-da-ana")

            let stale = try await Self.leave(app: app, bearer: bia.token, confirmingDeletionOf: old.id)

            XCTAssertEqual(stale.status, .conflict)
            XCTAssertEqual(stale.error?.code, .householdDeletionNotConfirmed)
            let current = try await Self.getCurrent(app: app, bearer: bia.token)
            XCTAssertEqual(current.dto?.id, house.id, "a Bia continua na casa da Ana")
            XCTAssertEqual(current.dto?.memberCount, 2)
            let devices = try await Self.rowCount(app: app, table: "device_tokens", householdID: house.id)
            XCTAssertEqual(devices, 1, "o aparelho da Bia continua registrado na casa")
        }
    }

    func testMalformedLeaveBodyIsRejectedAndDeletesNothing() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)

            let notAnID = try await Self.leaveWithRawBody(app: app, bearer: ana.token, json: ["confirmsDeletionOfHouseholdID": "sim"])
            let missingField = try await Self.leaveWithRawBody(app: app, bearer: ana.token, json: ["confirmsHouseholdDeletion": "true"])

            XCTAssertEqual(notAnID, .badRequest)
            XCTAssertEqual(missingField, .badRequest, "corpo presente sem o id não é confirmação nem saída comum")
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, house.id)
        }
    }

    /// Decisão do Joel de 29/11/2026 (item 2): sozinho, com confirmação, a saída apaga a casa
    /// e tudo o que há nela — linhas de todas as tabelas da casa e as fotos no armazenamento.
    func testSoleMemberConfirmingDeletesHouseholdAndEverythingInIt() async throws {
        try await TestSupport.withApp { app in
            let fake = FakeObjectStorageClient()
            app.objectStorageClient = fake
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            _ = try await Self.postInvite(app: app, bearer: ana.token)
            try await Self.postDevice(app: app, bearer: ana.token, apnsToken: "device-token-casa-apagada")
            let recado = try await Self.postRecado(app: app, bearer: ana.token, request: CreateRecadoRequest(
                text: "Consulta da vó na quinta",
                mentionedUserIDs: [ana.id],
                eventAt: Date().addingTimeInterval(2 * 24 * 3600),
                remindOffsetSeconds: ReminderOffset.fifteenMinutes.rawValue
            ))
            try await Self.postComment(app: app, bearer: ana.token, recadoID: recado.id, text: "anotado", mentionedUserIDs: [ana.id])
            try await Self.putReaction(app: app, bearer: ana.token, recadoID: recado.id, kind: .love)
            let photoKeys = try await Self.uploadPhotos(app: app, bearer: ana.token, recadoID: recado.id, fake: fake, count: 2)

            try await Self.assertHouseholdTablesMatchSchema(app: app)
            for table in Self.householdTables {
                let before = try await Self.rowCount(app: app, table: table, householdID: house.id)
                XCTAssertGreaterThan(before, 0, "controle: \(table) tem linha antes da exclusão")
            }

            let result = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)

            XCTAssertEqual(result.status, .noContent)
            for table in Self.householdTables {
                let after = try await Self.rowCount(app: app, table: table, householdID: house.id)
                XCTAssertEqual(after, 0, "\(table) não guarda nada da casa apagada")
            }
            let deleted = await fake.deletedKeys
            XCTAssertEqual(Set(deleted), Set(photoKeys), "as fotos saem do armazenamento, não ficam órfãs")
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.status, .forbidden, "Ana volta a não ter casa")
            let fresh = try await Self.postHousehold(app: app, bearer: ana.token, name: "Casa nova")
            XCTAssertNotEqual(fresh.id, house.id, "e pode criar outra")
        }
    }

    func testStorageFailureKeepsHouseholdAndRetryFinishes() async throws {
        try await TestSupport.withApp { app in
            let fake = FakeObjectStorageClient()
            app.objectStorageClient = fake
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            let recado = try await Self.postRecado(app: app, bearer: ana.token, request: CreateRecadoRequest(text: "com foto"))
            let photoKeys = try await Self.uploadPhotos(app: app, bearer: ana.token, recadoID: recado.id, fake: fake, count: 3)
            await fake.failNextDelete()

            let failed = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)

            XCTAssertEqual(failed.status, .serviceUnavailable)
            XCTAssertEqual(failed.error?.code, .internalError)
            XCTAssertEqual(failed.error?.message, "Não foi possível apagar a casa agora. Tente de novo.")
            let stillThere = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(stillThere.dto?.id, house.id, "a casa continua, com todas as linhas")
            let photosLeft = try await Self.rowCount(app: app, table: "recado_photos", householdID: house.id)
            XCTAssertEqual(photosLeft, 3, "o 503 não apaga nenhuma linha do banco")

            let retry = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)

            XCTAssertEqual(retry.status, .noContent)
            let deleted = await fake.deletedKeys
            XCTAssertEqual(Set(deleted), Set(photoKeys))
            let gone = try await Self.rowCount(app: app, table: "households", householdID: house.id)
            XCTAssertEqual(gone, 0)
        }
    }

    /// Também a ordem determinística "`join` antes, exclusão depois": a entrada terminou, e a
    /// saída confirmada encontra dois membros.
    func testConfirmationNeverDeletesHouseholdWithOtherMembers() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            let code = try await Self.postInvite(app: app, bearer: ana.token)
            let bia = try await Self.makeUserAndToken(app: app, displayName: "Bia")
            let joined = try await Self.postJoin(app: app, bearer: bia.token, code: code)
            XCTAssertEqual(joined.status, .ok)

            let onlyAdmin = try await Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)
            XCTAssertEqual(onlyAdmin.status, .conflict)
            XCTAssertEqual(onlyAdmin.error?.code, .lastAdmin, "único admin com outros membros continua barrado")
            let afterRefusal = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(afterRefusal.dto?.memberCount, 2, "a casa não foi apagada com a Bia dentro")

            let adult = try await Self.leave(app: app, bearer: bia.token, confirmingDeletionOf: house.id)
            XCTAssertEqual(adult.status, .noContent, "quem não é o único sai normalmente")

            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, house.id, "a confirmação nunca apaga casa com mais alguém")
            XCTAssertEqual(current.dto?.memberCount, 1)
        }
    }

    /// Ordem determinística "exclusão antes, `join` depois": o convite morreu na cascata, e o
    /// código passa a não existir (404), nunca 200 nem 500.
    func testJoinAfterHouseholdDeletedIsRefusedAsInvalidInvite() async throws {
        try await TestSupport.withApp { app in
            let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin")
            let house = try await Self.postHousehold(app: app, bearer: admin.token)
            let code = try await Self.postInvite(app: app, bearer: admin.token)
            let joiner = try await Self.makeUserAndToken(app: app, displayName: "Chegando")

            let deleted = try await Self.leave(app: app, bearer: admin.token, confirmingDeletionOf: house.id)
            XCTAssertEqual(deleted.status, .noContent)
            let joined = try await Self.postJoin(app: app, bearer: joiner.token, code: code)

            XCTAssertEqual(joined.status, .notFound)
            XCTAssertEqual(joined.error?.code, .inviteInvalid)
            let joinerNow = try await Self.getCurrent(app: app, bearer: joiner.token)
            XCTAssertEqual(joinerNow.status, .forbidden, "ninguém numa casa apagada")
        }
    }

    /// Guarda de regressão, não prova da garantia: exclusão e entrada em paralelo, cinco
    /// vezes, sem controle de quem pega a trava primeiro. Pode passar sem nunca exercitar o
    /// ramo da exclusão contra um `join` em espera; esse ramo é provado, com ordem
    /// determinística, por `OneHouseholdPerUserTests.testJoinWaitingOnLockWhenHouseholdIsDeletedGetsGone`
    /// (Task 2), e as duas ordens simples pelos dois testes acima. Aqui só se exige que
    /// nenhum resultado fuja do permitido.
    func testDeletingHouseholdWhileSomeoneJoinsNeverStrandsTheJoiner() async throws {
        try await TestSupport.withApp { app in
            for round in 0..<5 {
                let admin = try await Self.makeUserAndToken(app: app, displayName: "Admin \(round)")
                let house = try await Self.postHousehold(app: app, bearer: admin.token)
                let code = try await Self.postInvite(app: app, bearer: admin.token)
                let joiner = try await Self.makeUserAndToken(app: app, displayName: "Chegando \(round)")

                async let leaving = Self.leave(app: app, bearer: admin.token, confirmingDeletionOf: house.id)
                async let joining = Self.postJoin(app: app, bearer: joiner.token, code: code)
                let (leaveResult, joinResult) = try await (leaving, joining)

                switch leaveResult.status {
                case .noContent:
                    XCTAssertTrue(
                        [HTTPStatus.notFound, .gone].contains(joinResult.status),
                        "rodada \(round): o convite morreu com a casa; nunca 200 nem 500 (veio \(joinResult.status))"
                    )
                    let joinerNow = try await Self.getCurrent(app: app, bearer: joiner.token)
                    XCTAssertEqual(joinerNow.status, .forbidden, "rodada \(round): ninguém numa casa apagada")
                case .conflict:
                    XCTAssertEqual(leaveResult.error?.code, .lastAdmin, "rodada \(round)")
                    XCTAssertEqual(joinResult.status, .ok, "rodada \(round): a entrada ganhou a trava")
                    let adminNow = try await Self.getCurrent(app: app, bearer: admin.token)
                    XCTAssertEqual(adminNow.dto?.id, house.id)
                    XCTAssertEqual(adminNow.dto?.memberCount, 2)
                default:
                    XCTFail("rodada \(round): status inesperado na saída: \(leaveResult.status)")
                }
            }
        }
    }

    func testTwoDevicesDeletingAtOnceEndInOneDeletionAndOneForbidden() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)

            async let first = Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)
            async let second = Self.leave(app: app, bearer: ana.token, confirmingDeletionOf: house.id)
            let (one, two) = try await (first, second)

            XCTAssertEqual([one.status.code, two.status.code].sorted(), [204, 403].sorted(), "nunca 500")
        }
    }

    // MARK: Corridas com ordem fixa (trava da casa segurada pelo teste)

    /// A saída confirmada passou pelo middleware vendo um membro só e parou na trava; enquanto
    /// esperava, alguém entrou na casa. Os membros são relidos já com a trava: a casa não é
    /// apagada com a Bia dentro, e a Ana, único admin, recebe `lastAdmin`.
    func testConfirmedLeaveWaitingOnLockWhileSomeoneJoinsKeepsHousehold() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            let bia = try await Self.makeUserAndToken(app: app, displayName: "Bia")
            let anaToken = ana.token
            let houseID = house.id
            let biaID = bia.id

            let result = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: houseID,
                blockedRequest: { try await Self.leave(app: app, bearer: anaToken, confirmingDeletionOf: houseID) },
                beforeReleasing: { sql in
                    try await Self.insertMembership(userID: biaID, householdID: houseID, on: sql)
                }
            )

            XCTAssertEqual(result.status, .conflict)
            XCTAssertEqual(result.error?.code, .lastAdmin, "com outro membro, a confirmação é ignorada")
            let current = try await Self.getCurrent(app: app, bearer: bia.token)
            XCTAssertEqual(current.dto?.id, houseID, "a casa continua, com a Bia dentro")
            XCTAssertEqual(current.dto?.memberCount, 2)
        }
    }

    /// Dois aparelhos da mesma pessoa, com ordem fixa: a casa foi apagada enquanto a segunda
    /// saída esperava a trava. A trava volta nula e a resposta é 403, nunca 500.
    func testLeaveWaitingOnLockWhenHouseholdIsDeletedGetsForbidden() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            let anaToken = ana.token
            let houseID = house.id

            let result = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: houseID,
                blockedRequest: { try await Self.leave(app: app, bearer: anaToken, confirmingDeletionOf: houseID) },
                beforeReleasing: { sql in
                    try await sql.raw("DELETE FROM households WHERE id = \(bind: houseID)").run()
                }
            )

            XCTAssertEqual(result.status, .forbidden)
            XCTAssertEqual(result.error?.code, .forbidden)
            XCTAssertEqual(result.error?.message, "Você ainda não pertence a uma casa.")
        }
    }

    /// Removida enquanto esperava a trava: a filiação relida sob a trava já não existe, e a
    /// saída responde 403 como o middleware, sem apagar nada nem a casa.
    func testLeaveWaitingOnLockAfterBeingRemovedGetsForbidden() async throws {
        try await TestSupport.withApp { app in
            let ana = try await Self.makeUserAndToken(app: app, displayName: "Ana")
            let house = try await Self.postHousehold(app: app, bearer: ana.token)
            let bia = try await Self.makeUserAndToken(app: app, displayName: "Bia")
            let code = try await Self.postInvite(app: app, bearer: ana.token)
            let joined = try await Self.postJoin(app: app, bearer: bia.token, code: code)
            XCTAssertEqual(joined.status, .ok)
            let biaToken = bia.token
            let biaID = bia.id
            let houseID = house.id

            let result = try await TestSupport.whileHoldingHouseholdLock(
                app: app,
                householdID: houseID,
                blockedRequest: { try await Self.leave(app: app, bearer: biaToken, confirmingDeletionOf: houseID) },
                beforeReleasing: { sql in
                    try await sql.raw("""
                        DELETE FROM household_members WHERE household_id = \(bind: houseID) AND user_id = \(bind: biaID)
                        """).run()
                }
            )

            XCTAssertEqual(result.status, .forbidden)
            XCTAssertEqual(result.error?.code, .forbidden)
            let current = try await Self.getCurrent(app: app, bearer: ana.token)
            XCTAssertEqual(current.dto?.id, houseID, "a casa da Ana continua")
            XCTAssertEqual(current.dto?.memberCount, 1)
        }
    }

    /// INSERT direto pela conexão de teste do papel de runtime, já com o contexto da casa
    /// aplicado por `whileHoldingHouseholdLock` (mesmo molde de `OneHouseholdPerUserTests`).
    private static func insertMembership(userID: UUID, householdID: UUID, on sql: any SQLDatabase) async throws {
        try await sql.raw("""
            INSERT INTO household_members (id, household_id, user_id, role, created_at)
            VALUES (\(bind: UUID()), \(bind: householdID), \(bind: userID), 'adulto', now())
            """).run()
    }
}
