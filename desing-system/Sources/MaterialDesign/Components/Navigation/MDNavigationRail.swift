// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-nav-rail-collapsed.scss:23,25,29,31, _md-comp-nav-rail-item.scss:27,33, _md-comp-nav-rail-item-vertical.scss:21,23,25,31 e _md-comp-nav-rail.scss:30-46 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
import SwiftUI

/// Medidas do trilho de navegação recolhido (item vertical, ícone sobre rótulo).
public enum MDNavigationRailMetrics {
    public static let width: CGFloat = 96
    /// Espaço entre o topo do trilho e o primeiro item.
    public static let topSpace: CGFloat = 44
    /// Altura mínima de cada item.
    public static let itemHeight: CGFloat = 64
    /// Espaço entre os itens.
    public static let itemVerticalSpace: CGFloat = 4
    public static let indicatorWidth: CGFloat = 56
    public static let indicatorHeight: CGFloat = 32
    public static let iconSize: CGFloat = 24
    /// Espaço entre o indicador e o rótulo.
    public static let iconLabelSpace: CGFloat = 4
    public static let container: MDColorRole = .surface
    /// Bordas da área segura que o fundo atravessa. A lateral entra para o fundo cobrir o entalhe do iPhone deitado.
    public static let backgroundSafeAreaEdges: Edge.Set = [.top, .bottom, .leading]
    public static let label: MDTypeRole = .labelMedium
}

/// Trilho de navegação do Material, na lateral esquerda no Mac e em largura regular.
/// O fundo se estende pelas áreas seguras de cima, de baixo e da lateral.
public struct MDNavigationRail<ID: Hashable & Sendable>: View {
    @Binding private var selection: ID
    private let destinations: [MDNavigationDestination<ID>]

    public init(selection: Binding<ID>, destinations: [MDNavigationDestination<ID>]) {
        _selection = selection
        self.destinations = destinations
    }

    public var body: some View {
        VStack(spacing: MDNavigationRailMetrics.itemVerticalSpace) {
            MDNavigationItems(
                selection: $selection,
                destinations: destinations,
                metrics: MDNavigationItemMetrics(
                    indicatorWidth: MDNavigationRailMetrics.indicatorWidth,
                    indicatorHeight: MDNavigationRailMetrics.indicatorHeight,
                    iconSize: MDNavigationRailMetrics.iconSize,
                    iconLabelSpace: MDNavigationRailMetrics.iconLabelSpace,
                    verticalPadding: 0,
                    minHeight: MDNavigationRailMetrics.itemHeight,
                    label: MDNavigationRailMetrics.label
                ),
                fillsWidth: true
            )
        }
        .padding(.top, MDNavigationRailMetrics.topSpace)
        .frame(width: MDNavigationRailMetrics.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(MDRoleStyle(MDNavigationRailMetrics.container), ignoresSafeAreaEdges: MDNavigationRailMetrics.backgroundSafeAreaEdges)
        .accessibilityElement(children: .contain)
    }
}
