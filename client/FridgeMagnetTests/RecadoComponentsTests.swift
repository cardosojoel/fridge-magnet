import XCTest
import FridgeMagnetShared
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class RecadoComponentsTests: XCTestCase {
    func testReactionSelectionShowsContainerNotJustColor() {
        let off = FMReactionBar.buttonAppearance(isSelected: false)
        let on = FMReactionBar.buttonAppearance(isSelected: true)
        XCTAssertEqual(off.variant, .standard); XCTAssertFalse(off.isSelected)
        XCTAssertEqual(on.variant, .tonal); XCTAssertTrue(on.isSelected)
        XCTAssertNil(off.variant.colors(isSelected: off.isSelected).container)
        XCTAssertNotNil(on.variant.colors(isSelected: on.isSelected).container)
    }
    func testSixReactionsFitSmallestPhone() {   // Review Focus 3
        XCTAssertEqual(FMReactionBar.minimumWidth(for: .iOS), 288)
        // 375 menos o recuo do cartão e o da linha da lista (16 de cada lado, cada um)
        XCTAssertLessThanOrEqual(FMReactionBar.minimumWidth(for: .iOS), 375 - 4 * MDSpacing.s16)
    }
    func testInitialsForMissingOrBlankNames() {   // Review Focus 2
        XCTAssertEqual(FMMonogramAvatar.memberInitial(nil), "?")
        XCTAssertEqual(FMMonogramAvatar.memberInitial("   "), "?")
        XCTAssertEqual(FMMonogramAvatar.memberInitial("  ana"), "A")
        XCTAssertEqual(FMMonogramAvatar.commentInitial(nil), "S")
        XCTAssertEqual(FMMonogramAvatar.commentInitial("bruno"), "B")
        XCTAssertEqual(FMMonogramAvatar.size, 40)
    }
    func testMentionChipFallsBackToUnnamed() {   // Review Focus 2
        XCTAssertEqual(FMMentionChipRow.label(for: MentionDTO(userID: UUID(), displayName: nil)), "@Sem nome")
        XCTAssertEqual(FMMentionChipRow.label(for: MentionDTO(userID: UUID(), displayName: "Ana")), "@Ana")
    }
    func testRoleBadgeUsesCopyAndSymbols() {
        XCTAssertEqual([FMHouseholdRole.admin, .adult, .child].map(\.label), ["Admin", "Adulto", "Criança"])
        XCTAssertEqual([FMHouseholdRole.admin, .adult, .child].map(\.symbolName), ["crown.fill", "person.fill", "figure.child"])
    }
    func testTextOnPhotoUsesInverseSurface() {   // Review Focus 4
        XCTAssertEqual(FMOnPhotoLabel.container, .inverseSurface)
        XCTAssertEqual(FMOnPhotoLabel.content, .inverseOnSurface)
        for theme in MDTheme.allCases { for dark in [false, true] { for high in [false, true] {
            let s = MDColorScheme.resolve(theme: theme, dark: dark, highContrast: high)
            XCTAssertGreaterThanOrEqual(MDContrast.ratio(s[FMOnPhotoLabel.content], s[FMOnPhotoLabel.container]), high ? 7 : 4.5)
        } } }
    }
    func testComponentsBuild() {
        let mention = MentionDTO(userID: UUID(), displayName: "Ana")
        let comment = CommentDTO(id: UUID(), authorID: UUID(), authorDisplayName: nil, text: "x",
                                 mentions: [mention], createdAt: .now, isMine: false)
        _ = FMReactionBar(reactions: [ReactionCountDTO(kind: .love, count: 2)], myReaction: .love) { _ in }
        _ = FMCommentRow(comment: comment)
        _ = FMMentionChipRow(mentions: [mention])
        _ = FMMonogramAvatar(initial: "A")
        _ = FMRoleBadge(role: .admin)
        _ = FMPinnedBadge()
        _ = FMOnPhotoLabel("x", systemImage: "pin")
        _ = FMPhotoDateBadge(capturedAt: .distantPast, postedAt: .now)
    }
}
