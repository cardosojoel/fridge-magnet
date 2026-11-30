import XCTest
import SwiftUI
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class MuralFeedScreensTests: XCTestCase {
    func testComposeShortcutIsCommandN() {
        XCTAssertEqual(MuralFeedView.composeShortcutKey, KeyEquivalent("n"))
    }
    func testCardIsFilledAndPhotoBleedsToCardEdge() {
        XCTAssertEqual(RecadoCard.cardVariant, .filled)
        XCTAssertEqual(RecadoCard.photoBleed, MDCardMetrics.padding)
    }
    func testFeedBuilds() { _ = MuralFeedView() }
}
