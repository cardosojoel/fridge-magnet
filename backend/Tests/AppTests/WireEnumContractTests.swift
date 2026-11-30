import Foundation
import FridgeMagnetShared
import XCTest

/// A18 — contrato dos enums do fio. Estrito por padrão (é o que o servidor usa em todo
/// pedido); tolerante só com a chave de `userInfo` que o cliente liga para ler respostas.
final class WireEnumContractTests: XCTestCase {
    private func json(_ text: String) -> Data { Data(text.utf8) }

    private var lenient: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.userInfo[.fridgeMagnetLenientEnums] = true
        return decoder
    }

    func testStrictDecodingRejectsValuesOutsideTheKnownSet() {
        let strict = JSONDecoder()
        XCTAssertThrowsError(try strict.decode(SetReactionRequest.self, from: json(#"{"kind":"fire"}"#)))
        XCTAssertThrowsError(try strict.decode(UpdateMemberRoleRequest.self, from: json(#"{"role":"idoso"}"#)))
        XCTAssertThrowsError(try strict.decode(UpdateProfileRequest.self, from: json(#"{"gender":"outro"}"#)))
    }

    func testStrictDecodingRejectsTheUnknownSentinelItself() {
        let strict = JSONDecoder()
        XCTAssertThrowsError(try strict.decode(SetReactionRequest.self, from: json(#"{"kind":"_unknown"}"#)))
        XCTAssertThrowsError(try strict.decode(UpdateMemberRoleRequest.self, from: json(#"{"role":"_unknown"}"#)))
        XCTAssertThrowsError(try strict.decode(UpdateProfileRequest.self, from: json(#"{"gender":"_unknown"}"#)))
    }

    func testStrictDecodingStillAcceptsEveryKnownValue() throws {
        let strict = JSONDecoder()
        for kind in ReactionKind.knownCases {
            let decoded = try strict.decode(SetReactionRequest.self, from: json(#"{"kind":"\#(kind.rawValue)"}"#))
            XCTAssertEqual(decoded.kind, kind)
        }
        for role in MemberRole.knownCases {
            let decoded = try strict.decode(UpdateMemberRoleRequest.self, from: json(#"{"role":"\#(role.rawValue)"}"#))
            XCTAssertEqual(decoded.role, role)
        }
        for gender in Gender.knownCases {
            let decoded = try strict.decode(UpdateProfileRequest.self, from: json(#"{"gender":"\#(gender.rawValue)"}"#))
            XCTAssertEqual(decoded.gender, gender)
        }
    }

    func testLenientDecodingMapsUnknownValuesToUnknownCase() throws {
        let count = try lenient.decode(ReactionCountDTO.self, from: json(#"{"kind":"fire","count":1}"#))
        XCTAssertEqual(count.kind, .unknown)
        let household = try lenient.decode(
            HouseholdDTO.self,
            from: json(#"{"id":"11111111-1111-1111-1111-111111111111","name":"Casa","memberCount":2,"myRole":"idoso"}"#)
        )
        XCTAssertEqual(household.myRole, .unknown)
        let user = try lenient.decode(
            UserDTO.self, from: json(#"{"id":"22222222-2222-2222-2222-222222222222","gender":"outro"}"#)
        )
        XCTAssertEqual(user.gender, .unknown)
        let known = try lenient.decode(ReactionCountDTO.self, from: json(#"{"kind":"love","count":3}"#))
        XCTAssertEqual(known.kind, .love, "a leitura tolerante não muda valor conhecido")
    }

    func testUnknownCaseIsNeverEncoded() {
        XCTAssertThrowsError(try JSONEncoder().encode(SetReactionRequest(kind: .unknown)))
        XCTAssertThrowsError(try JSONEncoder().encode(UpdateMemberRoleRequest(role: .unknown)))
        XCTAssertThrowsError(try JSONEncoder().encode(UpdateProfileRequest(gender: .unknown)))
    }

    func testKnownCasesKeepDeclarationOrderAndLeaveUnknownOut() {
        XCTAssertEqual(ReactionKind.knownCases, [.love, .laugh, .wow, .sad, .like, .thanks])
        XCTAssertEqual(MemberRole.knownCases, [.admin, .adulto, .crianca])
        XCTAssertEqual(Gender.knownCases, [.feminino, .masculino, .naoInformado])
        XCTAssertNil(MemberRole(knownRawValue: "_unknown"))
        XCTAssertNil(ReactionKind(knownRawValue: "fire"))
        XCTAssertEqual(MemberRole(knownRawValue: "admin"), .admin)
    }
}
