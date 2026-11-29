// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-nav-bar.scss:24,26,30,32,40,42,46,50,52,54,56,60,62,64,66,68 e _md-comp-nav-bar-item-vertical.scss:21-29 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
// Sem sombra, embora o token peça nível 2 (L34): o desenho reserva sombra ao FAB, ao cartão elevated e à barra superior ao rolar.
import SwiftUI

/// Cores de um item de navegação (barra e trilho têm as mesmas).
public struct MDNavigationItemColors: Equatable, Sendable {
    public let icon: MDColorRole
    public let label: MDColorRole
    /// Cor da cápsula do indicador; `nil` quando o item não está selecionado.
    public let indicator: MDColorRole?

    public init(icon: MDColorRole, label: MDColorRole, indicator: MDColorRole?) {
        self.icon = icon
        self.label = label
        self.indicator = indicator
    }

    /// Camada de estado, igual no item ativo e no inativo.
    public static let stateLayer: MDColorRole = .onSecondaryContainer

    /// Selecionado: ícone `onSecondaryContainer`, rótulo `secondary`, indicador `secondaryContainer`.
    /// Não selecionado: ícone e rótulo `onSurfaceVariant`, sem indicador.
    public static func resolve(isSelected: Bool) -> MDNavigationItemColors {
        isSelected
            ? MDNavigationItemColors(icon: .onSecondaryContainer, label: .secondary, indicator: .secondaryContainer)
            : MDNavigationItemColors(icon: .onSurfaceVariant, label: .onSurfaceVariant, indicator: nil)
    }
}

/// Medidas da barra de navegação (item vertical, ícone sobre rótulo).
public enum MDNavigationBarMetrics {
    /// Altura mínima da barra.
    public static let height: CGFloat = 64
    public static let indicatorWidth: CGFloat = 56
    public static let indicatorHeight: CGFloat = 32
    public static let iconSize: CGFloat = 24
    /// Espaço entre o indicador e o rótulo.
    public static let indicatorLabelSpace: CGFloat = 4
    /// Espaço acima e abaixo do conteúdo do item (`container-between-space`).
    public static let itemVerticalPadding: CGFloat = 6
    public static let container: MDColorRole = .surfaceContainer
    public static let label: MDTypeRole = .labelMedium
}

/// Barra de navegação do Material, embaixo da tela em largura compacta.
/// Os itens ficam acima da área segura de baixo, e o fundo se estende por baixo dela.
public struct MDNavigationBar<ID: Hashable & Sendable>: View {
    @Binding private var selection: ID
    private let destinations: [MDNavigationDestination<ID>]

    public init(selection: Binding<ID>, destinations: [MDNavigationDestination<ID>]) {
        _selection = selection
        self.destinations = destinations
    }

    public var body: some View {
        HStack(spacing: 0) {
            MDNavigationItems(
                selection: $selection,
                destinations: destinations,
                metrics: MDNavigationItemMetrics(
                    indicatorWidth: MDNavigationBarMetrics.indicatorWidth,
                    indicatorHeight: MDNavigationBarMetrics.indicatorHeight,
                    iconSize: MDNavigationBarMetrics.iconSize,
                    iconLabelSpace: MDNavigationBarMetrics.indicatorLabelSpace,
                    verticalPadding: MDNavigationBarMetrics.itemVerticalPadding,
                    minHeight: MDNavigationBarMetrics.height,
                    label: MDNavigationBarMetrics.label
                ),
                fillsWidth: true
            )
        }
        .frame(maxWidth: .infinity, minHeight: MDNavigationBarMetrics.height)
        .background(MDRoleStyle(MDNavigationBarMetrics.container), ignoresSafeAreaEdges: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}
