import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Transporte que devolve sempre o mesmo JSON literal — o servidor "do futuro", com valores
/// que esta versão do app não conhece.
private struct CannedJSONTransport: APIClientTransport {
    let status: Int
    let json: String

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

/// A18 — um app antigo continua funcionando quando o servidor ganha um valor novo de reação,
/// papel ou gênero: a resposta decodifica, o valor vira `.unknown`, a interface não o desenha
/// e ele nunca volta ao servidor.
@MainActor
final class TolerantDecodingTests: XCTestCase {
    private func client(status: Int = 200, json: String) -> APIClient {
        APIClient(transport: CannedJSONTransport(status: status, json: json), baseURL: URL(string: "http://test.local")!)
    }

    func testFeedWithReactionUnknownToThisVersionStillDecodes() async throws {
        let json = """
        {"items":[{"id":"11111111-1111-1111-1111-111111111111","authorID":"22222222-2222-2222-2222-222222222222",\
        "authorDisplayName":"Ana","isMine":false,"text":"oi","sequence":1,\
        "createdAt":"2026-11-29T12:00:00Z","updatedAt":"2026-11-29T12:00:00Z","photos":[],"mentions":[],\
        "reactions":[{"kind":"love","count":2},{"kind":"fire","count":1}],"myReaction":"fire",\
        "commentCount":0,"latestComments":[],"canPin":false,"canArchive":false,"canUnarchive":false}],\
        "nextCursor":null,"pinned":[]}
        """
        let page = try await client(json: json).feed(cursor: nil)
        let recado = try XCTUnwrap(page.items.first)
        XCTAssertEqual(recado.reactions.map(\.kind), [.love, .unknown])
        XCTAssertEqual(recado.myReaction, .unknown)
    }

    func testHouseholdWithRoleUnknownToThisVersionStillDecodesAndIsNotAdmin() async throws {
        let json = #"{"id":"11111111-1111-1111-1111-111111111111","name":"Casa","memberCount":2,"myRole":"idoso"}"#
        let household = try await client(json: json).currentHousehold()
        XCTAssertEqual(household?.myRole, .unknown)
        XCTAssertNotEqual(household?.myRole, .admin)
    }

    func testMembersWithRoleUnknownToThisVersionShowAsMember() async throws {
        let json = """
        [{"id":"11111111-1111-1111-1111-111111111111","userID":"22222222-2222-2222-2222-222222222222",\
        "displayName":"Vó","role":"idoso","joinedAt":"2026-11-29T12:00:00Z","isSelf":false}]
        """
        let members = try await client(json: json).members()
        XCTAssertEqual(members.first?.role, .unknown)
        XCTAssertEqual(members.first?.role.asHouseholdRole, .member)
    }

    func testSessionWithGenderUnknownToThisVersionStillDecodes() async throws {
        defer { KeychainTokenStore.delete() }
        let json = #"{"accessToken":"a","refreshToken":"r","expiresIn":900,"user":{"id":"11111111-1111-1111-1111-111111111111","gender":"outro"}}"#
        let session = try await client(json: json).createSession(
            provider: .apple, identityToken: "token-de-teste", displayName: nil, gender: nil
        )
        XCTAssertEqual(session.user.gender, .unknown)
    }

    func testUnknownErrorCodeFallsBackToHTTPStatus() async {
        let api = client(status: 409, json: #"{"code":"rateLimited","message":"x"}"#)
        do {
            _ = try await api.joinHousehold(code: "ABC234")
            XCTFail("esperava erro")
        } catch {
            XCTAssertEqual(error as? APIClientError, .http(status: 409))
        }
    }

    func testUnknownValuesAreNeverSentBack() {
        XCTAssertThrowsError(try ServerWire.encoder.encode(SetReactionRequest(kind: .unknown)))
    }

    func testReactionBarOffersAndCountsOnlyKnownKinds() {
        XCTAssertEqual(ReactionKind.knownCases, [.love, .laugh, .wow, .sad, .like, .thanks])
        let visible = FMReactionBar.visibleSummaryEntries([
            ReactionCountDTO(kind: .love, count: 2),
            ReactionCountDTO(kind: .unknown, count: 1),
            ReactionCountDTO(kind: .unknown, count: 4),
            ReactionCountDTO(kind: .wow, count: 0),
        ])
        XCTAssertEqual(visible, [ReactionCountDTO(kind: .love, count: 2)])
    }
}
