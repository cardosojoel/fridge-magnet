import XCTest
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class NavigationShellTests: XCTestCase {
    func testTabsAreMuralThenCasaWithCopyAndSymbols() {
        XCTAssertEqual(FMAppTab.destinations.map(\.id), [.mural, .casa])
        XCTAssertEqual(FMAppTab.destinations.map(\.title), [FMCopy.muralTabLabel, FMCopy.householdTabLabel])
        XCTAssertEqual(FMAppTab.destinations.map(\.systemImage), ["rectangle.stack", "house.fill"])
    }
    func testTabsGetCommandOneAndTwo() {
        let keys: [Character?] = FMAppTab.destinations.indices.map { MDNavigationLayout.shortcutKey(forIndex: $0) }
        XCTAssertEqual(keys, ["1", "2"])
    }
    func testTopBarScrollIgnoresBounceAndInsets() {   // Review Focus 5
        XCTAssertFalse(FMTopBarScroll.isScrolled(contentOffsetY: 0, topInset: 0))
        XCTAssertFalse(FMTopBarScroll.isScrolled(contentOffsetY: -64, topInset: 64))
        XCTAssertFalse(FMTopBarScroll.isScrolled(contentOffsetY: -120, topInset: 64))   // puxar para atualizar
        XCTAssertTrue(FMTopBarScroll.isScrolled(contentOffsetY: -60, topInset: 64))
        XCTAssertTrue(FMTopBarScroll.isScrolled(contentOffsetY: 10, topInset: 0))
    }
}
