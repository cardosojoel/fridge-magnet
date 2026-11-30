import SwiftUI
import XCTest
@testable import FridgeMagnet

@MainActor
final class FMCopySessionTests: XCTestCase {
    func testSignOutCopy() {
        XCTAssertEqual(FMCopy.sessionSignOutLabel, "Sair da conta")
        XCTAssertEqual(FMCopy.sessionSignOutConfirmButton, "Sair da conta")
        XCTAssertEqual(
            FMCopy.sessionSignOutConfirmMessage,
            "Sair da conta neste aparelho? Os avisos e lembretes da sua conta deixam de aparecer aqui até você entrar de novo."
        )
    }

    /// Prova de compilação: constrói o modificador e a tela sem avaliar `body`. Não prova que a
    /// linha aparece na tela; isso fica com a verificação humana 1 e 6.
    func testSignOutConfirmationCompiles() {
        _ = Text(FMCopy.sessionSignOutLabel).signOutConfirmation(isPresented: .constant(false)) {}
        _ = HouseholdView()
    }
}
