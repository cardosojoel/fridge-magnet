// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-filled-text-field.scss:25,35,47,55,59,61,119,125,137,155 e _md-comp-outlined-text-field.scss:34,42,44,54,120,124,178; espaços de tokens/_md-comp-filled-field.scss:136,143,248,251-265 e tokens/_md-comp-outlined-field.scss:222-240 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
import SwiftUI
import Accessibility

/// Variante do campo de texto.
public enum MDTextFieldVariant: String, CaseIterable, Sendable {
    /// Contêiner preenchido, indicador em linha na base.
    case filled
    /// Sem preenchimento, indicador em contorno.
    case outlined
}

/// Cores, largura do indicador e regras de rótulo de um campo de texto num estado.
/// Função pura: desabilitado vence erro, e erro vence foco na cor (a largura do indicador ainda cresce com o foco).
public struct MDTextFieldAppearance: Equatable, Sendable {
    /// Contêiner; `nil` no outlined.
    public let container: MDRoleStyle?
    /// Linha inferior (filled) ou contorno (outlined).
    public let indicator: MDRoleStyle
    public let indicatorWidth: CGFloat
    public let label: MDRoleStyle
    public let supporting: MDRoleStyle
    public let input: MDRoleStyle
    /// Texto de exemplo (prompt): esmaece junto com o resto quando o campo está desabilitado.
    public let placeholder: MDRoleStyle
    /// O rótulo sobe e diminui quando o campo está focado ou preenchido.
    public let labelIsFloating: Bool
    /// O texto de exemplo aparece: campo vazio, sem rótulo ou com rótulo e foco.
    public let placeholderVisible: Bool

    public init(
        container: MDRoleStyle?, indicator: MDRoleStyle, indicatorWidth: CGFloat, label: MDRoleStyle,
        supporting: MDRoleStyle, input: MDRoleStyle, placeholder: MDRoleStyle = MDRoleStyle(.onSurfaceVariant),
        labelIsFloating: Bool, placeholderVisible: Bool
    ) {
        self.container = container
        self.indicator = indicator
        self.indicatorWidth = indicatorWidth
        self.label = label
        self.supporting = supporting
        self.input = input
        self.placeholder = placeholder
        self.labelIsFloating = labelIsFloating
        self.placeholderVisible = placeholderVisible
    }

    public static func resolve(
        variant: MDTextFieldVariant, isFocused: Bool, isError: Bool, isEnabled: Bool, isPopulated: Bool, hasLabel: Bool
    ) -> MDTextFieldAppearance {
        let floating = hasLabel && (isFocused || isPopulated)
        let placeholderVisible = !isPopulated && (!hasLabel || isFocused)

        guard isEnabled else {
            let faded = MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.content)
            return MDTextFieldAppearance(
                container: variant == .filled ? MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.filledFieldContainer) : nil,
                indicator: variant == .filled ? faded : MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.outline),
                indicatorWidth: 1,
                label: faded, supporting: faded, input: faded, placeholder: faded,
                labelIsFloating: floating, placeholderVisible: placeholderVisible
            )
        }

        let indicatorRole: MDColorRole = isError ? .error : (isFocused ? .primary : (variant == .filled ? .onSurfaceVariant : .outline))
        let focusedWidth: CGFloat = variant == .filled ? 2 : 3
        return MDTextFieldAppearance(
            container: variant == .filled ? MDRoleStyle(.surfaceContainerHighest) : nil,
            indicator: MDRoleStyle(indicatorRole),
            indicatorWidth: isFocused ? focusedWidth : 1,
            label: MDRoleStyle(isError ? .error : (isFocused ? .primary : .onSurfaceVariant)),
            supporting: MDRoleStyle(isError ? .error : .onSurfaceVariant),
            input: MDRoleStyle(.onSurface),
            labelIsFloating: floating, placeholderVisible: placeholderVisible
        )
    }
}

/// Medidas do campo de texto (`_md-comp-*-text-field.scss` e `tokens/_md-comp-{filled,outlined}-field.scss`).
public enum MDTextFieldMetrics {
    public static let minHeight: CGFloat = 56
    public static let horizontalPadding: CGFloat = 16
    /// Lateral do lado que tem ícone.
    public static let iconSidePadding: CGFloat = 12
    public static let verticalPaddingWithLabel: CGFloat = 8
    public static let verticalPaddingWithoutLabel: CGFloat = 16
    public static let iconSize: CGFloat = 24
    public static let iconTextSpace: CGFloat = 16
    public static let supportingTopSpace: CGFloat = 4
    public static let supportingHorizontalPadding: CGFloat = 16
    /// Folga de cada lado do rótulo flutuante no recorte do contorno (outlined).
    public static let outlinedLabelGap: CGFloat = 4
    /// O filled arredonda só os cantos de cima: `MDRoundedShape(.extraSmall, edges: .top)`.
    public static let corner: MDCorner = .extraSmall
    public static let input: MDTypeRole = .bodyLarge
    public static let label: MDTypeRole = .bodyLarge
    public static let floatingLabel: MDTypeRole = .bodySmall
    public static let supporting: MDTypeRole = .bodySmall
}

/// Campo de texto do Material 3 (filled e outlined) sobre o `TextField` nativo.
/// O rótulo desenhado fica fora da acessibilidade: o campo se anuncia como `label ?? placeholder`, com o texto de
/// apoio ou de erro como dica. O tremor do campo de código não mora aqui.
public struct MDTextField<Trailing: View>: View {
    @Binding private var text: String
    private let placeholder: String
    private let label: String?
    private let variant: MDTextFieldVariant
    private let supportingText: String?
    private let errorText: String?
    private let leadingSystemImage: String?
    private let axis: Axis
    private let externalFocus: FocusState<Bool>.Binding?
    private let trailing: Trailing
    private let hasTrailing: Bool

    @FocusState private var ownFocus: Bool
    @Environment(\.isEnabled) private var isEnabled

    public init(
        text: Binding<String>,
        placeholder: String,
        label: String? = nil,
        variant: MDTextFieldVariant = .filled,
        supportingText: String? = nil,
        errorText: String? = nil,
        leadingSystemImage: String? = nil,
        axis: Axis = .horizontal,
        focus: FocusState<Bool>.Binding? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        _text = text
        self.placeholder = placeholder
        self.label = label
        self.variant = variant
        self.supportingText = supportingText
        self.errorText = errorText
        self.leadingSystemImage = leadingSystemImage
        self.axis = axis
        self.externalFocus = focus
        let trailingView = trailing()
        self.trailing = trailingView
        self.hasTrailing = !(trailingView is EmptyView)
    }

    private var isFocused: Bool { externalFocus?.wrappedValue ?? ownFocus }
    private var visibleError: String? { errorText.flatMap { $0.isEmpty ? nil : $0 } }
    private var visibleMessage: String? { visibleError ?? supportingText.flatMap { $0.isEmpty ? nil : $0 } }
    private var hasLabel: Bool { label != nil }

    private var appearance: MDTextFieldAppearance {
        .resolve(
            variant: variant, isFocused: isFocused, isError: visibleError != nil, isEnabled: isEnabled,
            isPopulated: !text.isEmpty, hasLabel: hasLabel
        )
    }

    /// Onde o texto começa, contado da borda do contêiner.
    private var textLeading: CGFloat {
        leadingSystemImage == nil
            ? MDTextFieldMetrics.horizontalPadding
            : MDTextFieldMetrics.iconSidePadding + MDTextFieldMetrics.iconSize + MDTextFieldMetrics.iconTextSpace
    }

    public var body: some View {
        let a = appearance
        VStack(alignment: .leading, spacing: MDTextFieldMetrics.supportingTopSpace) {
            container(a)
            if let message = visibleMessage {
                Text(message)
                    .mdTypography(MDTextFieldMetrics.supporting)
                    .foregroundStyle(a.supporting)
                    .padding(.horizontal, MDTextFieldMetrics.supportingHorizontalPadding)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: errorText) { _, new in
            if let new, !new.isEmpty { AccessibilityNotification.Announcement(new).post() }
        }
        .mdAnimation(.indicator, value: a.labelIsFloating)
    }

    private func container(_ a: MDTextFieldAppearance) -> some View {
        let faded = MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.content)
        let iconStyle = isEnabled ? MDRoleStyle(.onSurfaceVariant) : faded
        let trailingStyle = isEnabled ? MDRoleStyle(visibleError != nil ? .error : .onSurfaceVariant) : faded
        return HStack(spacing: MDTextFieldMetrics.iconTextSpace) {
            if let leadingSystemImage {
                MDInputGlyph(systemName: leadingSystemImage, size: MDTextFieldMetrics.iconSize)
                    .foregroundStyle(iconStyle)
                    .allowsHitTesting(false)   // o toque no ícone cai no focusSurface e foca o campo
            }
            inputArea(a)
            if hasTrailing {
                trailing.foregroundStyle(trailingStyle)
            }
        }
        .padding(.leading, leadingSystemImage == nil ? MDTextFieldMetrics.horizontalPadding : MDTextFieldMetrics.iconSidePadding)
        .padding(.trailing, hasTrailing ? MDTextFieldMetrics.iconSidePadding : MDTextFieldMetrics.horizontalPadding)
        .frame(minHeight: MDTextFieldMetrics.minHeight)
        .background {
            if let fill = a.container {
                MDRoundedShape(MDTextFieldMetrics.corner, edges: .top).fill(fill)
            }
        }
        .background { focusSurface }
        .overlay { indicator(a) }
        .overlay { floatingLabel(a) }
    }

    /// Por trás do contêiner inteiro: o `TextField` de uma linha só ocupa a altura da letra, e o resto dos 56 (respiros,
    /// linha do rótulo flutuante, ícone inicial) cairia em área vazia. Um toque ali foca o campo, sem `onTapGesture`.
    /// Fica fora da acessibilidade e do ciclo de foco do teclado: o campo já é o elemento.
    private var focusSurface: some View {
        Button {
            if let externalFocus { externalFocus.wrappedValue = true } else { ownFocus = true }
        } label: {
            Color.clear.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityHidden(true)
    }

    private func inputArea(_ a: MDTextFieldAppearance) -> some View {
        let filledWithLabel = variant == .filled && hasLabel
        return VStack(spacing: 0) {
            if filledWithLabel {
                // Reserva a linha do rótulo flutuante; escala com a letra grande e não aparece nem é lida.
                Text(verbatim: " ").mdTypography(MDTextFieldMetrics.floatingLabel).hidden()
            }
            field(a)
        }
        .padding(.vertical, filledWithLabel ? MDTextFieldMetrics.verticalPaddingWithLabel : MDTextFieldMetrics.verticalPaddingWithoutLabel)
    }

    @ViewBuilder
    private func field(_ a: MDTextFieldAppearance) -> some View {
        let core = TextField(
            label ?? placeholder,
            text: $text,
            prompt: Text(verbatim: a.placeholderVisible ? placeholder : "").foregroundStyle(a.placeholder),
            axis: axis
        )
        .textFieldStyle(.plain)
        .mdTypography(MDTextFieldMetrics.input)
        .foregroundStyle(a.input)
        .tint(MDRoleStyle(visibleError != nil ? .error : .primary))
        .focusEffectDisabled()
        // Sem altura flexível: ela subia até o contêiner e o campo tomava a folha inteira fora de uma lista rolável.
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(label ?? placeholder)
        .accessibilityHint(visibleMessage ?? "")
        if let externalFocus {
            core.focused(externalFocus)
        } else {
            core.focused($ownFocus)
        }
    }

    @ViewBuilder
    private func indicator(_ a: MDTextFieldAppearance) -> some View {
        switch variant {
        case .filled:
            Rectangle()
                .fill(a.indicator)
                .frame(height: a.indicatorWidth)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
        case .outlined:
            MDRoundedShape(MDTextFieldMetrics.corner)
                .strokeBorder(a.indicator, lineWidth: a.indicatorWidth)
                .mask { outlineMask(a) }
                .allowsHitTesting(false)
        }
    }

    /// Máscara do contorno: opaca, com um recorte do tamanho do rótulo flutuante (mais a folga de cada lado).
    private func outlineMask(_ a: MDTextFieldAppearance) -> some View {
        Rectangle()
            .overlay(alignment: .topLeading) {
                if let label {
                    Text(label)
                        .mdTypography(MDTextFieldMetrics.floatingLabel)
                        .lineLimit(1)
                        .foregroundStyle(.clear)
                        .padding(.horizontal, MDTextFieldMetrics.outlinedLabelGap)
                        .background(Color.black)
                        .alignmentGuide(.top) { $0.height / 2 }
                        .padding(.leading, textLeading - MDTextFieldMetrics.outlinedLabelGap)
                        .blendMode(.destinationOut)
                        .opacity(a.labelIsFloating ? 1 : 0)
                }
            }
            .compositingGroup()
    }

    /// O rótulo desenhado: no meio do campo em repouso; no topo (filled) ou sobre a borda (outlined) quando flutua.
    @ViewBuilder
    private func floatingLabel(_ a: MDTextFieldAppearance) -> some View {
        if let label {
            let floats = a.labelIsFloating
            let straddlesBorder = variant == .outlined && floats
            Text(label)
                .mdTypography(floats ? MDTextFieldMetrics.floatingLabel : MDTextFieldMetrics.label)
                .foregroundStyle(a.label)
                .lineLimit(1)
                .alignmentGuide(.top) { d in straddlesBorder ? d.height / 2 : d[.top] }
                .padding(.leading, textLeading)
                .padding(.trailing, MDTextFieldMetrics.horizontalPadding)
                .padding(.top, variant == .filled && floats ? MDTextFieldMetrics.verticalPaddingWithLabel : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: floats ? .topLeading : .leading)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

extension MDTextField where Trailing == EmptyView {
    public init(
        text: Binding<String>,
        placeholder: String,
        label: String? = nil,
        variant: MDTextFieldVariant = .filled,
        supportingText: String? = nil,
        errorText: String? = nil,
        leadingSystemImage: String? = nil,
        axis: Axis = .horizontal,
        focus: FocusState<Bool>.Binding? = nil
    ) {
        self.init(
            text: text, placeholder: placeholder, label: label, variant: variant, supportingText: supportingText,
            errorText: errorText, leadingSystemImage: leadingSystemImage, axis: axis, focus: focus
        ) { EmptyView() }
    }
}
