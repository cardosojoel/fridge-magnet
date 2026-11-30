import XCTest
import MaterialDesign
import SwiftUI
@testable import FridgeMagnet

@MainActor
final class MuralSheetsTests: XCTestCase {
    func testArchivedTitleMovesToSystemBar() {
        XCTAssertEqual(ArchivedRecadosView.navigationTitleText, FMCopy.muralArchivedTitle)
    }

    func testCommentSendIndicatorTakesTheButtonSpace() {
        XCTAssertGreaterThanOrEqual(RecadoDetailView.sendIndicatorSize, MDTouchTarget.minimum)
        XCTAssertGreaterThanOrEqual(RecadoDetailView.sendIndicatorSize, MDIconButtonMetrics.containerSize)
    }

    func testSheetsBuild() {
        _ = MentionPickerView(initiallySelected: []) { _ in }
        _ = LocationSearchView { _ in }
        _ = ReminderConfigView(initialEventAt: nil, initialOffset: nil) { _, _ in }
        _ = ArchivedRecadosView()
    }
}
