// Origem: regra de barra ou trilho, atalhos e destinos vivos do desenho do pacote
// (docs/superpowers/specs/2026-11-29-material-design-system-design.md, "Componentes do pacote" e "Aplicação nas telas");
// não vem de token do material-web. O item comum de barra e trilho compõe MDStateLayer, MDMotionSpec e MDTouchTarget.
import SwiftUI

/// Um destino de navegação: o identificador, o título e o símbolo (e, opcionalmente, o símbolo quando selecionado).
/// O título vem do app; o pacote não cria texto.
public struct MDNavigationDestination<ID: Hashable & Sendable>: Identifiable, Sendable {
    public let id: ID
    public let title: String
    public let systemImage: String
    public let selectedSystemImage: String?

    public init(_ id: ID, title: String, systemImage: String, selectedSystemImage: String? = nil) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.selectedSystemImage = selectedSystemImage
    }
}

/// Barra de navegação embaixo ou trilho de navegação na lateral.
public enum MDNavigationVariant: Sendable {
    case bar, rail
}

/// Como um destino aparece no contêiner: os ocultos continuam vivos, mas sem toque, sem leitura de tela,
/// sem atalho de teclado e fora da ordem de foco por teclado.
public struct MDDestinationVisibility: Equatable, Sendable {
    public let opacity: Double
    public let allowsHitTesting: Bool
    public let accessibilityHidden: Bool
    /// Desliga os controles do destino (`.disabled`): sem isso, `opacity` e `allowsHitTesting` não impedem
    /// que um atalho de teclado (⌘N, por exemplo) dispare o botão escondido nem que o Tab pare nele.
    public let controlsDisabled: Bool

    public init(opacity: Double, allowsHitTesting: Bool, accessibilityHidden: Bool, controlsDisabled: Bool = false) {
        self.opacity = opacity
        self.allowsHitTesting = allowsHitTesting
        self.accessibilityHidden = accessibilityHidden
        self.controlsDisabled = controlsDisabled
    }
}

/// Regras puras da navegação adaptável.
public enum MDNavigationLayout {
    /// Trilho sempre no Mac e em largura regular; barra em largura compacta ou desconhecida.
    public static func variant(horizontalSizeClass: UserInterfaceSizeClass?, platform: MDPlatform) -> MDNavigationVariant {
        if platform == .macOS { return .rail }
        return horizontalSizeClass == .regular ? .rail : .bar
    }

    /// Tecla do atalho (com ⌘) do destino na posição: 0…8 viram "1"…"9"; fora disso não há atalho.
    public static func shortcutKey(forIndex index: Int) -> Character? {
        guard (0...8).contains(index) else { return nil }
        return Character(String(index + 1))
    }

    /// Destino que aparece: a seleção, se estiver entre os destinos; senão o primeiro; sem destinos, nenhum.
    public static func visibleID<ID: Equatable>(selection: ID, ids: [ID]) -> ID? {
        ids.contains(selection) ? selection : ids.first
    }

    /// Visível: opaco, tocável e lido. Oculto: transparente, sem toque, fora da leitura de tela
    /// e com os controles desligados (sem atalho de teclado nem foco por teclado).
    public static func visibility(isVisible: Bool) -> MDDestinationVisibility {
        isVisible
            ? MDDestinationVisibility(opacity: 1, allowsHitTesting: true, accessibilityHidden: false, controlsDisabled: false)
            : MDDestinationVisibility(opacity: 0, allowsHitTesting: false, accessibilityHidden: true, controlsDisabled: true)
    }
}

/// Medidas de um item vertical (ícone sobre rótulo), iguais na barra e no trilho salvo a altura e o espaço vertical.
struct MDNavigationItemMetrics {
    let indicatorWidth: CGFloat
    let indicatorHeight: CGFloat
    let iconSize: CGFloat
    let iconLabelSpace: CGFloat
    let verticalPadding: CGFloat
    let minHeight: CGFloat
    let label: MDTypeRole
}

/// Lista de botões de destino, com seleção, indicador, atalho ⌘1…⌘9 e traço de selecionado.
struct MDNavigationItems<ID: Hashable & Sendable>: View {
    @Binding var selection: ID
    let destinations: [MDNavigationDestination<ID>]
    let metrics: MDNavigationItemMetrics
    let fillsWidth: Bool

    var body: some View {
        let selected = MDNavigationLayout.visibleID(selection: selection, ids: destinations.map(\.id))
        ForEach(Array(destinations.enumerated()), id: \.element.id) { index, destination in
            let isSelected = destination.id == selected
            Button {
                selection = destination.id
            } label: {
                Text(destination.title)
            }
            .buttonStyle(MDNavigationItemStyle(
                systemImage: isSelected ? (destination.selectedSystemImage ?? destination.systemImage) : destination.systemImage,
                isSelected: isSelected,
                metrics: metrics,
                fillsWidth: fillsWidth
            ))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .keyboardShortcut(MDNavigationLayout.shortcutKey(forIndex: index).map {
                KeyboardShortcut(KeyEquivalent($0), modifiers: .command)
            })
        }
    }
}

/// Desenho do item: indicador em cápsula atrás do ícone, camada de estado na cápsula e rótulo embaixo.
struct MDNavigationItemStyle: ButtonStyle {
    let systemImage: String
    let isSelected: Bool
    let metrics: MDNavigationItemMetrics
    let fillsWidth: Bool

    func makeBody(configuration: Configuration) -> some View {
        MDNavigationItemBody(
            label: configuration.label,
            systemImage: systemImage,
            isSelected: isSelected,
            isPressed: configuration.isPressed,
            metrics: metrics,
            fillsWidth: fillsWidth
        )
    }
}

private struct MDNavigationItemBody<Label: View>: View {
    let label: Label
    let systemImage: String
    let isSelected: Bool
    let isPressed: Bool
    let metrics: MDNavigationItemMetrics
    let fillsWidth: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    var body: some View {
        let colors = MDNavigationItemColors.resolve(isSelected: isSelected)
        let state = MDInteractionState(isEnabled: isEnabled, isHovered: isHovered, isFocused: isFocused, isPressed: isPressed)
        let indicatorShape = MDRoundedShape(.full)

        VStack(spacing: metrics.iconLabelSpace) {
            Image(systemName: systemImage)
                .resizable()
                .scaledToFit()
                .frame(width: metrics.iconSize, height: metrics.iconSize)
                .foregroundStyle(MDRoleStyle(colors.icon))
                .frame(width: metrics.indicatorWidth, height: metrics.indicatorHeight)
                .background {
                    ZStack {
                        indicatorShape
                            .fill(MDRoleStyle(colors.indicator ?? .secondaryContainer))
                            .opacity(colors.indicator == nil ? 0 : 1)
                            .scaleEffect(x: colors.indicator == nil ? 0.5 : 1, y: 1)
                            .mdAnimation(.indicator, value: isSelected)
                        indicatorShape
                            .fill(MDRoleStyle(MDNavigationItemColors.stateLayer, opacity: MDStateLayer.opacity(for: state)))
                            .mdAnimation(.stateLayer, value: state)
                    }
                }
                .accessibilityHidden(true)
            label
                .mdTypography(metrics.label)
                .foregroundStyle(MDRoleStyle(colors.label))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(.vertical, metrics.verticalPadding)
        .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: metrics.minHeight)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .mdTouchTarget()
    }
}
