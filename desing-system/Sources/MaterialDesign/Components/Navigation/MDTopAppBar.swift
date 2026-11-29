// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-app-bar.scss:29,35,37,39,43,45,47,57,59 e _md-comp-app-bar-small.scss:22,40 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
// `titleInsetWithoutLeading` (16) não tem token: decisão deste pacote, MDSpacing.s16.
import SwiftUI

/// Cor e elevação da barra superior, que mudam quando o conteúdo rola por baixo dela.
public struct MDTopAppBarAppearance: Equatable, Sendable {
    public let container: MDColorRole
    public let elevation: MDElevation

    public init(container: MDColorRole, elevation: MDElevation) {
        self.container = container
        self.elevation = elevation
    }

    /// Parada: `surface`, nível 0. Com o conteúdo rolado: `surfaceContainer`, nível 2.
    public static func resolve(isScrolled: Bool) -> MDTopAppBarAppearance {
        isScrolled
            ? MDTopAppBarAppearance(container: .surfaceContainer, elevation: .level2)
            : MDTopAppBarAppearance(container: .surface, elevation: .level0)
    }
}

/// Medidas e cores da barra superior pequena.
public enum MDTopAppBarMetrics {
    /// Altura mínima.
    public static let height: CGFloat = 64
    public static let leadingSpace: CGFloat = 4
    public static let trailingSpace: CGFloat = 4
    /// Recuo do título quando não há ícone no início.
    public static let titleInsetWithoutLeading: CGFloat = MDSpacing.s16
    public static let title: MDTypeRole = .titleLarge
    public static let titleColor: MDColorRole = .onSurface
    public static let leadingIconColor: MDColorRole = .onSurface
    public static let trailingIconColor: MDColorRole = .onSurfaceVariant
}

/// Barra superior pequena do Material, só para as telas raiz (as empilhadas ficam com a barra do sistema).
/// O fundo se estende sob a área segura de cima; a sombra aparece só ao rolar e só na forma de fundo.
public struct MDTopAppBar<Leading: View, Trailing: View>: View {
    private let title: String
    private let isScrolled: Bool
    private let leading: Leading
    private let trailing: Trailing

    public init(
        title: String,
        isScrolled: Bool = false,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.isScrolled = isScrolled
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        let appearance = MDTopAppBarAppearance.resolve(isScrolled: isScrolled)
        let hasLeading = Leading.self != EmptyView.self

        HStack(spacing: 0) {
            if hasLeading {
                leading.foregroundStyle(MDRoleStyle(MDTopAppBarMetrics.leadingIconColor))
            }
            Text(title)
                .mdTypography(MDTopAppBarMetrics.title)
                .foregroundStyle(MDRoleStyle(MDTopAppBarMetrics.titleColor))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing.foregroundStyle(MDRoleStyle(MDTopAppBarMetrics.trailingIconColor))
        }
        .padding(.leading, hasLeading ? MDTopAppBarMetrics.leadingSpace : MDTopAppBarMetrics.titleInsetWithoutLeading)
        .padding(.trailing, MDTopAppBarMetrics.trailingSpace)
        .frame(maxWidth: .infinity, minHeight: MDTopAppBarMetrics.height)
        .background(MDRoleStyle(appearance.container), ignoresSafeAreaEdges: .top)
        .background {
            // Forma de fundo que leva a sombra; fica atrás do fundo acima, que cobre a parte de cima da sombra.
            Rectangle()
                .fill(MDRoleStyle(appearance.container))
                .mdShadow(appearance.elevation)
        }
    }
}

extension MDTopAppBar where Leading == EmptyView, Trailing == EmptyView {
    /// Só o título.
    public init(title: String, isScrolled: Bool = false) {
        self.init(title: title, isScrolled: isScrolled, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

extension MDTopAppBar where Leading == EmptyView {
    /// Título e ações no fim, sem ícone no início.
    public init(title: String, isScrolled: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, isScrolled: isScrolled, leading: { EmptyView() }, trailing: trailing)
    }
}
