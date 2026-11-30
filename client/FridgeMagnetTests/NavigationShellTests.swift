import XCTest
import SwiftUI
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

    // Tocar de novo na aba já selecionada voltava à raiz com o TabView nativo; os itens do
    // contêiner do Material só fazem `selection = destino`, então o aviso vem da seleção.
    private final class SelectionBox {
        var tab: FMAppTab = .mural
        var reselected: [FMAppTab] = []
    }

    private func makeSelection(_ box: SelectionBox) -> Binding<FMAppTab> {
        let base = Binding(get: { box.tab }, set: { box.tab = $0 })
        return FMAppTab.selection(base) { box.reselected.append($0) }
    }

    func testTappingTheSelectedTabAgainReportsReselection() {
        let box = SelectionBox()
        box.tab = .casa
        let selection = makeSelection(box)
        selection.wrappedValue = .casa
        selection.wrappedValue = .casa
        XCTAssertEqual(box.reselected, [.casa, .casa])
        XCTAssertEqual(box.tab, .casa)
    }

    func testSwitchingTabsDoesNotReportReselection() {
        let box = SelectionBox()
        let selection = makeSelection(box)
        selection.wrappedValue = .casa
        selection.wrappedValue = .mural
        XCTAssertEqual(box.reselected, [])
        XCTAssertEqual(box.tab, .mural)
    }

    func testSelectionReadsTheUnderlyingValue() {
        let box = SelectionBox()
        let selection = makeSelection(box)
        box.tab = .casa
        XCTAssertEqual(selection.wrappedValue, .casa)
    }
}
