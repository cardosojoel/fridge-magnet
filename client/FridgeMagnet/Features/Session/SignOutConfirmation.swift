import SwiftUI

extension View {
    /// Diálogo de confirmação de "Sair da conta" — o mesmo na aba Casa e na tela de quem
    /// ainda não tem casa (decisão do Joel de 29/11/2026). Este diálogo só pede a confirmação;
    /// ao confirmar, `SessionStore.signOut` encerra a sessão neste aparelho de qualquer jeito,
    /// com ou sem rede, e o servidor só revoga a sessão e para de mandar avisos para ele.
    func signOutConfirmation(isPresented: Binding<Bool>, onConfirm: @escaping () -> Void) -> some View {
        confirmationDialog(FMCopy.sessionSignOutLabel, isPresented: isPresented, titleVisibility: .visible) {
            Button(FMCopy.sessionSignOutConfirmButton, role: .destructive, action: onConfirm)
            Button(FMCopy.cancelButtonLabel, role: .cancel) {}
        } message: {
            Text(FMCopy.sessionSignOutConfirmMessage)
        }
    }
}
