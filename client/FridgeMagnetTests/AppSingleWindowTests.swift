#if os(macOS)
import AppKit
import XCTest
@testable import FridgeMagnet

/// A3 no Mac: cada janela monta um `RootView` com o próprio `SessionStore`, e o aviso de sessão
/// encerrada tem um dono só (o último que hidratou). Com duas janelas, fechar a última deixa a
/// outra sem aviso, presa com erro quando a sessão acaba. Por isso o app fica com uma janela só
/// também pelos caminhos que não passam pelo menu Arquivo: link externo e abas de janela.
@MainActor
final class AppSingleWindowTests: XCTestCase {
    /// Janelas de conteúdo do app (deixa de fora painéis, menus e janelas auxiliares do sistema).
    private static func contentWindows() -> [NSWindow] {
        NSApp.windows.filter { !($0 is NSPanel) && $0.canBecomeMain && $0.isVisible }
    }

    /// Espera a janela que o app hospedeiro abre ao iniciar.
    private func waitForFirstWindow() async throws {
        for _ in 0..<50 where Self.contentWindows().isEmpty {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertFalse(Self.contentWindows().isEmpty, "o app hospedeiro abre uma janela ao iniciar")
    }

    /// Um link `fridgemagnet://` chegando com o app aberto (é por ele que chegam os convites) vai
    /// para a janela que já existe. Sem a preferência por eventos externos, a cena abre outra
    /// janela, com outro `SessionStore`.
    func testExternalLinkWithAppOpenDoesNotOpenASecondWindow() async throws {
        try await waitForFirstWindow()
        let before = Self.contentWindows()
        XCTAssertEqual(before.count, 1)
        // Se a janela nova aparecer (o defeito), ela é fechada no fim para não pesar nos outros testes.
        addTeardownBlock { @MainActor in
            for window in Self.contentWindows() where !before.contains(window) { window.close() }
        }

        // Formato que o roteador de links ignora (não é `join`): o teste não deixa código de
        // convite pendente no app hospedeiro.
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kInternetEventClass),
            eventID: AEEventID(kAEGetURL),
            targetDescriptor: NSAppleEventDescriptor.currentProcess(),
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(NSAppleEventDescriptor(string: "fridgemagnet://teste-janela-unica"), forKeyword: keyDirectObject)
        _ = try event.sendEvent(options: [.noReply], timeout: 5)

        // Dá tempo para o evento ser entregue e para uma janela nova, se houver, aparecer.
        for _ in 0..<20 where Self.contentWindows().count < 2 {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(Self.contentWindows().count, 1, "o link vai para a janela aberta, sem abrir outra")
    }

    /// Com abas de janela ligadas, o menu Visualizar ganha "Mostrar Barra de Abas" e a barra ganha o
    /// botão "+", que cria outra janela da cena. Desligadas, os dois somem.
    func testWindowTabsAreOff() async throws {
        try await waitForFirstWindow()
        XCTAssertFalse(NSWindow.allowsAutomaticWindowTabbing, "abas de janela abririam outra janela pelo botão +")
    }
}
#endif
