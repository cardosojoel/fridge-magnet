// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-{assist,filter,input,suggestion}-chip.scss; espaços de tokens/_md-comp-assist-chip.scss:103-106 e tokens/_md-comp-filter-chip.scss:145-150; distância de 8 entre chips de chips/internal/_chip-set.scss:10 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). Contorno dos chips interativos em `outline` (desvio deliberado do pacote, registrado nas restrições globais do plano).
import SwiftUI

/// Os quatro tipos de chip do Material 3.
public enum MDChipKind: String, CaseIterable, Sendable {
    case assist, filter, input, suggestion

    /// Só filter e input têm estado selecionado; para assist e suggestion `isSelected` é ignorado.
    var supportsSelection: Bool { self == .filter || self == .input }

    /// Cores em repouso (nível 0). Selecionado: contêiner `secondaryContainer`, sem contorno.
    public func colors(isSelected: Bool) -> MDComponentColors {
        if supportsSelection && isSelected {
            return MDComponentColors(
                container: MDRoleStyle(.secondaryContainer), content: MDRoleStyle(.onSecondaryContainer),
                outline: nil, stateLayer: .onSecondaryContainer, elevation: .level0
            )
        }
        let role: MDColorRole = self == .assist ? .onSurface : .onSurfaceVariant
        return MDComponentColors(
            container: nil, content: MDRoleStyle(role), outline: MDRoleStyle(.outline), stateLayer: role, elevation: .level0
        )
    }

    /// Cor do ícone inicial.
    public func leadingIconColor(isSelected: Bool) -> MDColorRole {
        switch (self, supportsSelection && isSelected) {
        case (.filter, true): .onSecondaryContainer
        case (.input, true): .primary
        case (.input, false): .onSurfaceVariant
        default: .primary
        }
    }

    /// A marca de seleção aparece só no filter selecionado.
    public func showsCheckmark(isSelected: Bool) -> Bool {
        self == .filter && isSelected
    }
}

/// Medidas dos chips.
public enum MDChipMetrics {
    public static let height: CGFloat = 32
    public static let iconSize: CGFloat = 18
    public static let avatarSize: CGFloat = 24
    public static let horizontalPadding: CGFloat = 16
    /// Lateral do lado que tem ícone.
    public static let iconSidePadding: CGFloat = 8
    public static let iconLabelSpace: CGFloat = 8
    public static let outlineWidth: CGFloat = 1
    /// Distância entre chips de um conjunto.
    public static let spacing: CGFloat = 8
    public static let disabledContainerOpacity: Double = MDDisabledOpacity.chipContainer
    public static let corner: MDCorner = .small
    public static let label: MDTypeRole = .labelLarge
}

/// Ícone de SF Symbols num quadrado que cresce com a letra grande. Usado pelos componentes de entrada.
struct MDInputGlyph: View {
    @ScaledMetric private var side: CGFloat
    private let systemName: String

    init(systemName: String, size: CGFloat) {
        self.systemName = systemName
        _side = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        Image(systemName: systemName)
            .resizable()
            .scaledToFit()
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

/// Miolo de um chip: ícone inicial opcional, título e, no chip removível, o botão de remover
/// (que já traz o próprio respiro de 8 de cada lado, então o chip não soma o de 16 do fim).
private struct MDChipContent<Trailing: View>: View {
    let title: String
    let iconName: String?
    let iconStyle: MDRoleStyle
    let trailing: Trailing?

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: MDChipMetrics.iconLabelSpace) {
                if let iconName {
                    MDInputGlyph(systemName: iconName, size: MDChipMetrics.iconSize).foregroundStyle(iconStyle)
                }
                Text(title).mdTypography(MDChipMetrics.label).lineLimit(1)
            }
            if let trailing { trailing }
        }
        .padding(.leading, iconName == nil ? MDChipMetrics.horizontalPadding : MDChipMetrics.iconSidePadding)
        .padding(.trailing, trailing == nil ? MDChipMetrics.horizontalPadding : 0)
        .frame(minHeight: MDChipMetrics.height)
    }
}

/// Estilo de botão dos chips interativos: a superfície comum com a opacidade de desabilitado dos chips.
/// A área tocável passa dos 32 sem mexer no layout, para o conjunto de chips manter as distâncias de 8.
private struct MDChipButtonStyle: ButtonStyle {
    let colors: MDComponentColors

    func makeBody(configuration: Configuration) -> some View {
        MDInteractiveSurface(
            colors: colors,
            shape: MDRoundedShape(MDChipMetrics.corner),
            outlineWidth: MDChipMetrics.outlineWidth,
            disabledContainerOpacity: MDChipMetrics.disabledContainerOpacity,
            growsLayoutToTouchTarget: false,
            isPressed: configuration.isPressed
        ) {
            configuration.label
        }
    }
}

/// Fundo e contorno de um chip que não responde a toque (sem camada de estado nem sombra).
private struct MDChipDecoration: ViewModifier {
    let colors: MDComponentColors

    func body(content: Content) -> some View {
        let shape = MDRoundedShape(MDChipMetrics.corner)
        content
            .foregroundStyle(colors.content)
            .background { if let container = colors.container { shape.fill(container) } }
            .overlay { if let outline = colors.outline { shape.strokeBorder(outline, lineWidth: MDChipMetrics.outlineWidth) } }
    }
}

/// Chip interativo (assist, filter, input ou suggestion) sobre `Button`.
/// O filter selecionado troca o ícone inicial pela marca de seleção e ganha o traço de selecionado.
public struct MDChip: View {
    private let title: String
    private let kind: MDChipKind
    private let systemImage: String?
    private let isSelected: Bool
    private let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    public init(
        _ title: String, kind: MDChipKind = .assist, systemImage: String? = nil, isSelected: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.kind = kind
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    private var selected: Bool { kind.supportsSelection && isSelected }

    public var body: some View {
        let iconName = kind.showsCheckmark(isSelected: isSelected) ? "checkmark" : systemImage
        let iconStyle = isEnabled
            ? MDRoleStyle(kind.leadingIconColor(isSelected: isSelected))
            : MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.content)
        Button(action: action) {
            MDChipContent<EmptyView>(title: title, iconName: iconName, iconStyle: iconStyle, trailing: nil)
        }
        .buttonStyle(MDChipButtonStyle(colors: kind.colors(isSelected: isSelected)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .mdAnimation(.indicator, value: selected)
    }
}

/// Estilo do botão de remover: círculo com camada de estado ao pressionar; a área tocável passa dos 48.
private struct MDChipRemoveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let state = MDInteractionState(isEnabled: isEnabled, isPressed: configuration.isPressed)
        configuration.label
            .background { Circle().fill(MDRoleStyle(.onSurfaceVariant, opacity: MDStateLayer.opacity(for: state))) }
            .contentShape(Rectangle().inset(by: -MDChipMetrics.iconSidePadding))
    }
}

/// Chip de entrada (mencionado, convidado). O primeiro `init` só mostra; o segundo tem o botão de remover.
public struct MDInputChip: View {
    private let title: String
    private let systemImage: String?
    private let remove: (label: String, action: () -> Void)?

    @Environment(\.isEnabled) private var isEnabled

    public init(_ title: String, systemImage: String? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.remove = nil
    }

    public init(_ title: String, systemImage: String? = nil, removeAccessibilityLabel: String, onRemove: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.remove = (removeAccessibilityLabel, onRemove)
    }

    public var body: some View {
        let base = MDChipKind.input.colors(isSelected: false)
        let colors = isEnabled ? base : base.disabled(containerOpacity: MDChipMetrics.disabledContainerOpacity)
        let iconStyle = isEnabled
            ? MDRoleStyle(MDChipKind.input.leadingIconColor(isSelected: false))
            : MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.content)
        Group {
            if let remove {
                MDChipContent(
                    title: title, iconName: systemImage, iconStyle: iconStyle,
                    trailing: Button(action: remove.action) {
                        MDInputGlyph(systemName: "xmark", size: MDChipMetrics.iconSize)
                            .padding(.horizontal, MDChipMetrics.iconSidePadding)
                            .frame(height: MDChipMetrics.height)
                    }
                    .buttonStyle(MDChipRemoveButtonStyle())
                    .accessibilityLabel(remove.label)
                )
            } else {
                MDChipContent<EmptyView>(title: title, iconName: systemImage, iconStyle: iconStyle, trailing: nil)
            }
        }
        .modifier(MDChipDecoration(colors: colors))
        .accessibilityElement(children: remove == nil ? .combine : .contain)
    }
}

/// Selo que não responde a toque (fixado, papel na casa): sem contêiner, contorno `outlineVariant`, nível 0.
public struct MDStaticChip: View {
    private let title: String
    private let systemImage: String?

    public init(_ title: String, systemImage: String? = nil) {
        self.title = title
        self.systemImage = systemImage
    }

    public static let colors = MDComponentColors(
        container: nil, content: MDRoleStyle(.onSurface), outline: MDRoleStyle(.outlineVariant),
        stateLayer: .onSurface, elevation: .level0
    )

    public var body: some View {
        MDChipContent<EmptyView>(title: title, iconName: systemImage, iconStyle: MDRoleStyle(.primary), trailing: nil)
            .modifier(MDChipDecoration(colors: Self.colors))
            .accessibilityElement(children: .combine)
    }
}

/// Conjunto de chips com quebra de linha: cada chip na sua largura, linhas preenchidas da esquerda para a direita.
public struct MDChipFlow: Layout {
    private let spacing: CGFloat

    public init(spacing: CGFloat = MDChipMetrics.spacing) {
        self.spacing = spacing
    }

    /// Quebra gulosa: um item entra na linha enquanto couber com o espaço; item mais largo que a linha fica sozinho
    /// na dele. Devolve os índices de cada linha.
    public nonisolated static func rows(widths: [CGFloat], maxWidth: CGFloat, spacing: CGFloat) -> [[Int]] {
        var rows: [[Int]] = []
        var rowWidth: CGFloat = 0
        for (index, width) in widths.enumerated() {
            if rows.isEmpty || rowWidth + spacing + width > maxWidth {
                rows.append([index])
                rowWidth = width
            } else {
                rows[rows.count - 1].append(index)
                rowWidth += spacing + width
            }
        }
        return rows
    }

    private func arrange(_ subviews: Subviews, maxWidth: CGFloat) -> (rows: [[Int]], sizes: [CGSize]) {
        let sizes = subviews.map { subview -> CGSize in
            let ideal = subview.sizeThatFits(.unspecified)
            guard ideal.width > maxWidth else { return ideal }
            return subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
        }
        return (Self.rows(widths: sizes.map(\.width), maxWidth: maxWidth, spacing: spacing), sizes)
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let (rows, sizes) = arrange(subviews, maxWidth: maxWidth)
        var width: CGFloat = 0
        var height: CGFloat = 0
        for row in rows {
            let rowWidth = row.reduce(0) { $0 + sizes[$1].width } + spacing * CGFloat(row.count - 1)
            width = max(width, rowWidth)
            height += row.map { sizes[$0].height }.max() ?? 0
        }
        height += spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (rows, sizes) = arrange(subviews, maxWidth: bounds.width)
        var y = bounds.minY
        for row in rows {
            let rowHeight = row.map { sizes[$0].height }.max() ?? 0
            var x = bounds.minX
            for index in row {
                subviews[index].place(
                    at: CGPoint(x: x, y: y), anchor: .topLeading,
                    proposal: ProposedViewSize(width: sizes[index].width, height: sizes[index].height)
                )
                x += sizes[index].width + spacing
            }
            y += rowHeight + spacing
        }
    }
}
