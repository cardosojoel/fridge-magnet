// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/v0_192/_md-comp-outlined-segmented-button.scss:34,36-40,65,66,69-70,93,104,113; espaço 12 de labs/segmentedbutton/internal/_outlined-segmented-button.scss:22-23 e ícone + 8 de labs/segmentedbutton/internal/_shared.scss:104 (Material 3, v0.192; os valores são os mesmos na 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
import SwiftUI

/// Um segmento: o valor que ele escolhe, o título e um ícone opcional.
public struct MDSegment<Value: Hashable & Sendable>: Identifiable {
    public let value: Value
    public let title: String
    public let systemImage: String?
    public var id: Value { value }

    public init(_ value: Value, title: String, systemImage: String? = nil) {
        self.value = value
        self.title = title
        self.systemImage = systemImage
    }
}

/// Qual segmento está marcado.
public enum MDSegmentedSelection {
    /// Posição da seleção entre os valores; `nil` quando ela não está entre eles (nenhum segmento fica marcado).
    public static func index<Value: Equatable>(of selection: Value, in values: [Value]) -> Int? {
        values.firstIndex(of: selection)
    }
}

/// Cores do botão segmentado (outlined); contorno em `outline`.
public enum MDSegmentedButtonColors {
    public static func colors(isSelected: Bool) -> MDComponentColors {
        if isSelected {
            return MDComponentColors(
                container: MDRoleStyle(.secondaryContainer), content: MDRoleStyle(.onSecondaryContainer),
                outline: MDRoleStyle(.outline), stateLayer: .onSecondaryContainer, elevation: .level0
            )
        }
        return MDComponentColors(
            container: nil, content: MDRoleStyle(.onSurface), outline: MDRoleStyle(.outline),
            stateLayer: .onSurface, elevation: .level0
        )
    }

    /// O segmento selecionado ganha a marca de seleção, além da cor.
    public static func showsCheckmark(isSelected: Bool) -> Bool { isSelected }
}

/// Medidas do botão segmentado.
public enum MDSegmentedButtonMetrics {
    public static let height: CGFloat = 40
    public static let outlineWidth: CGFloat = 1
    public static let iconSize: CGFloat = 18
    public static let horizontalPadding: CGFloat = 12
    public static let iconLabelSpace: CGFloat = 8
    public static let corner: MDCorner = .full
    public static let label: MDTypeRole = .labelLarge
}

/// Onde o segmento está no grupo: só as pontas do grupo arredondam.
private struct MDSegmentShape: Shape {
    let roundsLeading: Bool
    let roundsTrailing: Bool

    func path(in rect: CGRect) -> Path {
        let r = rect.height / 2
        return UnevenRoundedRectangle(
            topLeadingRadius: roundsLeading ? r : 0, bottomLeadingRadius: roundsLeading ? r : 0,
            bottomTrailingRadius: roundsTrailing ? r : 0, topTrailingRadius: roundsTrailing ? r : 0,
            style: .continuous
        ).path(in: rect)
    }
}

/// Estilo de um segmento. Não usa `MDInteractiveSurface`: o grupo desenha o contorno e os divisores, e a área
/// tocável passa dos 40 sem mudar a altura do grupo (a superfície comum a infla para o mínimo de toque).
private struct MDSegmentButtonStyle: ButtonStyle {
    let colors: MDComponentColors
    let showsDivider: Bool
    let roundsLeading: Bool
    let roundsTrailing: Bool

    func makeBody(configuration: Configuration) -> some View {
        MDSegmentFace(
            colors: colors, showsDivider: showsDivider, roundsLeading: roundsLeading, roundsTrailing: roundsTrailing,
            isPressed: configuration.isPressed, label: configuration.label
        )
    }
}

private struct MDSegmentFace<Label: View>: View {
    let colors: MDComponentColors
    let showsDivider: Bool
    let roundsLeading: Bool
    let roundsTrailing: Bool
    let isPressed: Bool
    let label: Label

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    var body: some View {
        let state = MDInteractionState(isEnabled: isEnabled, isHovered: isHovered, isFocused: isFocused, isPressed: isPressed)
        let effective = isEnabled ? colors : colors.disabled()
        let shape = MDSegmentShape(roundsLeading: roundsLeading, roundsTrailing: roundsTrailing)
        let grow = max(0, (MDTouchTarget.minimum - MDSegmentedButtonMetrics.height) / 2)

        label
            .foregroundStyle(effective.content)
            .frame(minWidth: MDTouchTarget.minimum, minHeight: MDSegmentedButtonMetrics.height)
            .background {
                ZStack {
                    if let container = effective.container { shape.fill(container) }
                    shape.fill(MDRoleStyle(colors.stateLayer, opacity: MDStateLayer.opacity(for: state)))
                }
            }
            .overlay(alignment: .leading) {
                if showsDivider, let outline = effective.outline {
                    Rectangle().fill(outline).frame(width: MDSegmentedButtonMetrics.outlineWidth)
                }
            }
            .contentShape(Rectangle().inset(by: -grow))
            .onHover { isHovered = $0 }
            .mdAnimation(.stateLayer, value: state)
    }
}

/// Botão segmentado: um `Button` por segmento, o selecionado com a marca de seleção e o traço de selecionado.
/// O contorno e os divisores são do grupo; fora do domínio (`selection` que não é de nenhum segmento) nada fica marcado.
public struct MDSegmentedButton<Value: Hashable & Sendable>: View {
    private let selection: Binding<Value>
    private let segments: [MDSegment<Value>]
    private let accessibilityLabel: String

    @Environment(\.isEnabled) private var isEnabled

    public init(selection: Binding<Value>, segments: [MDSegment<Value>], accessibilityLabel: String) {
        self.selection = selection
        self.segments = segments
        self.accessibilityLabel = accessibilityLabel
    }

    public var body: some View {
        let selectedIndex = MDSegmentedSelection.index(of: selection.wrappedValue, in: segments.map(\.value))
        let outline = MDSegmentedButtonColors.colors(isSelected: false)
        let outlineStyle = (isEnabled ? outline : outline.disabled()).outline ?? MDRoleStyle(.outline)

        HStack(spacing: 0) {
            ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                let isSelected = index == selectedIndex
                Button {
                    selection.wrappedValue = segment.value
                } label: {
                    segmentLabel(segment, isSelected: isSelected)
                }
                .buttonStyle(MDSegmentButtonStyle(
                    colors: MDSegmentedButtonColors.colors(isSelected: isSelected),
                    showsDivider: index > 0, roundsLeading: index == 0, roundsTrailing: index == segments.count - 1
                ))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .overlay {
            MDRoundedShape(MDSegmentedButtonMetrics.corner)
                .strokeBorder(outlineStyle, lineWidth: MDSegmentedButtonMetrics.outlineWidth)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private func segmentLabel(_ segment: MDSegment<Value>, isSelected: Bool) -> some View {
        let iconName = MDSegmentedButtonColors.showsCheckmark(isSelected: isSelected) ? "checkmark" : segment.systemImage
        return HStack(spacing: MDSegmentedButtonMetrics.iconLabelSpace) {
            if let iconName {
                MDInputGlyph(systemName: iconName, size: MDSegmentedButtonMetrics.iconSize)
            }
            Text(segment.title).mdTypography(MDSegmentedButtonMetrics.label).lineLimit(1)
        }
        .padding(.horizontal, MDSegmentedButtonMetrics.horizontalPadding)
        .mdAnimation(.indicator, value: isSelected)
    }
}
