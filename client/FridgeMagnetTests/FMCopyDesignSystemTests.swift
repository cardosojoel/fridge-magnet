import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

@MainActor
final class FMCopyDesignSystemTests: XCTestCase {
    func testDeviceThemeCopy() {
        XCTAssertEqual(FMCopy.deviceThemeRowLabel, "Tema deste aparelho")
        XCTAssertEqual(FMCopy.deviceThemeBlue, "Azul")
        XCTAssertEqual(FMCopy.deviceThemePink, "Rosa")
        XCTAssertEqual(FMCopy.debugCatalogRowLabel, "Catálogo do design system")
    }
    func testRoleLabelsMovedVerbatim() {
        XCTAssertEqual(FMCopy.householdRoleAdmin, "Admin")
        XCTAssertEqual(FMCopy.householdRoleAdult, "Adulto")
        XCTAssertEqual(FMCopy.householdRoleChild, "Criança")
        XCTAssertEqual(FMCopy.householdRoleMember, "Membro")
    }
    func testMentionChipLabel() {
        XCTAssertEqual(FMCopy.muralMentionChipLabel("Ana"), "@Ana")
    }
    func testReactionAccessibilityLabelsArePortuguese() {
        let expected: [ReactionKind: String] = [.love: "Amei", .laugh: "Haha", .wow: "Uau", .sad: "Triste", .like: "Curti", .thanks: "Obrigado"]
        for kind in ReactionKind.knownCases {
            XCTAssertEqual(FMCopy.muralReactionAccessibilityLabel(kind), expected[kind], "\(kind)")
        }
    }
    func testNewAccessibilityCopy() {
        XCTAssertEqual(FMCopy.muralComposeRemovePhotoAccessibilityLabel, "Remover foto")
        XCTAssertEqual(FMCopy.onboardingModeAccessibilityLabel, "Criar casa ou entrar com código")
    }
}
