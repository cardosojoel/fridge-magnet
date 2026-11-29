// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-divider.scss:21,23 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). Recuo de 16 nas listas: _md-comp-list.scss:32,36.
import SwiftUI

/// Medidas e cor do divisor.
public enum MDDividerMetrics {
    public static let thickness: CGFloat = 1
    /// Recuo lateral usado dentro de listas.
    public static let listInset: CGFloat = 16
    public static let color: MDColorRole = .outlineVariant
}

/// Traço horizontal de 1 ponto em `outlineVariant`, com recuo opcional nas pontas. É decorativo: não aparece para a acessibilidade.
public struct MDDivider: View {
    private let leadingInset: CGFloat
    private let trailingInset: CGFloat

    public init(leadingInset: CGFloat = 0, trailingInset: CGFloat = 0) {
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
    }

    public var body: some View {
        Rectangle()
            .fill(MDRoleStyle(MDDividerMetrics.color))
            .frame(height: MDDividerMetrics.thickness)
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
            .accessibilityHidden(true)
    }
}
