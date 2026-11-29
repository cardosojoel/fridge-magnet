import SwiftUI

extension View {
    /// Aplica o tema de cor à árvore de views: a cor de destaque do sistema segue o papel `primary`.
    public func mdTheme(_ theme: MDTheme) -> some View {
        self
            .tint(MDRoleStyle(.primary))
            .environment(\.mdTheme, theme)
    }

    /// Fundo opaco do papel pedido, até as bordas da tela.
    public func mdBackground(_ role: MDColorRole = .surface) -> some View {
        background(MDRoleStyle(role), ignoresSafeAreaEdges: .all)
    }
}
