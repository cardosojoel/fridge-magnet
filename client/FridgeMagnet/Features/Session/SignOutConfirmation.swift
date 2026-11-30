import SwiftUI

extension View {
    /// Diálogo de confirmação de "Sair da conta" — o mesmo na aba Casa e na tela de quem
    /// ainda não tem casa (decisão do Joel de 29/11/2026). Quem decide o fim da sessão é o
    /// servidor (`SessionStore.signOut`); este diálogo só pede a confirmação.
    func signOutConfirmation(isPresented: Binding<Bool>, onConfirm: @escaping () -> Void) -> some View {
        confirmationDialog(FMCopy.sessionSignOutLabel, isPresented: isPresented, titleVisibility: .visible) {
            Button(FMCopy.sessionSignOutConfirmButton, role: .destructive, action: onConfirm)
            Button(FMCopy.cancelButtonLabel, role: .cancel) {}
        } message: {
            Text(FMCopy.sessionSignOutConfirmMessage)
        }
    }
}
