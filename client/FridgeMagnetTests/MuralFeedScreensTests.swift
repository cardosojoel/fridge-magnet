import XCTest
import SwiftUI
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class MuralFeedScreensTests: XCTestCase {
    func testComposeShortcutIsCommandN() {
        XCTAssertEqual(MuralFeedView.composeShortcutKey, KeyEquivalent("n"))
    }
    /// O atalho Command N é da janela: com o compose ou o detalhe abertos, não pode abrir outro.
    func testComposeShortcutDoesNothingWhileComposeOrDetailIsOpen() {
        XCTAssertTrue(MuralFeedView.canStartCompose(isComposePresented: false, hasOpenDetail: false))
        XCTAssertFalse(MuralFeedView.canStartCompose(isComposePresented: true, hasOpenDetail: false))
        XCTAssertFalse(MuralFeedView.canStartCompose(isComposePresented: false, hasOpenDetail: true))
        XCTAssertFalse(MuralFeedView.canStartCompose(isComposePresented: true, hasOpenDetail: true))
    }
    /// A lista reserva embaixo o espaço do botão flutuante (56 de botão mais 16 de cada lado).
    func testFeedReservesRoomForFloatingButton() {
        XCTAssertEqual(MuralFeedView.fabClearance, MDFABMetrics.size + 2 * MDFABMetrics.screenMargin)
        XCTAssertEqual(MuralFeedView.fabClearance, 88)
    }
    func testCardIsFilledAndPhotoBleedsToCardEdge() {
        XCTAssertEqual(RecadoCard.cardVariant, .filled)
        XCTAssertEqual(RecadoCard.photoBleed, MDCardMetrics.padding)
    }
    func testFeedBuilds() { _ = MuralFeedView() }
}

#if os(macOS)
import AppKit

extension MuralFeedScreensTests {
    /// Regressão da revisão da Task 8: a `WindowGroup` do app põe "Nova Janela" em Command N no
    /// menu Arquivo, o mesmo atalho do botão de criar recado. O app é de janela única, então o
    /// item sai do menu e o atalho fica só do compose.
    func testMenuBarHasNoCommandNItemSoComposeShortcutIsFree() async throws {
        let menu = try XCTUnwrap(NSApp.mainMenu, "o app hospedeiro tem barra de menus")
        // A barra de menus do SwiftUI é montada logo depois da abertura do app; dá uma folga curta.
        for _ in 0..<50 where Self.commandNItems(in: menu).isEmpty && Self.fileMenuItemCount(in: menu) == 0 {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertGreaterThan(Self.fileMenuItemCount(in: menu), 0, "o menu Arquivo já foi montado")
        XCTAssertEqual(Self.commandNItems(in: menu).map(\.title), [], "nenhum item de menu pode usar Command N")
    }

    private static func fileMenuItemCount(in menu: NSMenu) -> Int {
        menu.items.count > 1 ? (menu.items[1].submenu?.items.count ?? 0) : 0
    }

    private static func commandNItems(in menu: NSMenu) -> [NSMenuItem] {
        menu.items.flatMap { item -> [NSMenuItem] in
            var found: [NSMenuItem] = []
            if item.keyEquivalent.lowercased() == "n",
               item.keyEquivalentModifierMask.intersection(.deviceIndependentFlagsMask) == .command {
                found.append(item)
            }
            if let submenu = item.submenu { found += commandNItems(in: submenu) }
            return found
        }
    }
}
#endif
