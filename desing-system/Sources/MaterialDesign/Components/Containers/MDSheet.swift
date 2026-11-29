// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-sheet-bottom.scss:32,34 e _md-comp-scrim.scss:21,23 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). Espaço 24: material-web dialog/internal/_dialog.scss:110-111.
import SwiftUI

/// Medidas e papéis da folha que sobe na tela.
public enum MDSheetMetrics {
    public static let container: MDColorRole = .surfaceContainerLow
    public static let corner: MDCorner = .extraLarge
    public static let headerTitle: MDTypeRole = .titleLarge
    public static let headerPadding: CGFloat = 24
}

/// Véu sobre o conteúdo (por exemplo, no envio de uma foto).
public enum MDScrimMetrics {
    public static let color: MDColorRole = .scrim
    public static let opacity: Double = 0.32
}

extension View {
    /// Estilo Material para o conteúdo de uma folha (`.sheet`): fundo `surfaceContainerLow`; no iOS também raio 28 e a alça do sistema.
    /// Onde o sistema impuser vidro ou raio próprio, vale o do sistema.
    public func mdSheetStyle() -> some View {
        #if os(iOS)
        return self
            .presentationBackground(MDRoleStyle(MDSheetMetrics.container))
            .presentationCornerRadius(MDSheetMetrics.corner.radius ?? 28)
            .presentationDragIndicator(.visible)
        #else
        return self
            .presentationBackground(MDRoleStyle(MDSheetMetrics.container))
        #endif
    }
}

/// Cabeçalho de uma folha: título em `titleLarge`, `onSurface`, marcado como cabeçalho, com espaço de 24. Não faz navegação.
public struct MDSheetHeader: View {
    private let title: String

    public init(title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .mdTypography(MDSheetMetrics.headerTitle)
            .foregroundStyle(MDRoleStyle(.onSurface))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MDSheetMetrics.headerPadding)
            .accessibilityAddTraits(.isHeader)
    }
}
