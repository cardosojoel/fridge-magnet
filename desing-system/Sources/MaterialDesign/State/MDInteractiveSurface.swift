// Origem: composição deste pacote sobre MDComponentColors, MDStateLayer, MDElevation e MDTouchTarget; não vem de token do material-web.
import SwiftUI

/// Superfície comum dos controles: contêiner, sombra, camada de estado e contorno, com a área de toque mínima.
/// O chamador entrega o rótulo já com o espaço interno e a altura mínima do componente.
/// Por padrão a área de toque mínima entra no layout (`mdTouchTarget()`); com `growsLayoutToTouchTarget: false` só a área
/// tocável cresce e o layout fica do tamanho do desenho, para controles que vivem juntos (chips).
/// Mantém o anel de foco do sistema (não desliga `focusEffect`) e não tem ripple.
public struct MDInteractiveSurface<Label: View>: View {
    private let colors: MDComponentColors
    private let shape: MDRoundedShape
    private let outlineWidth: CGFloat
    private let disabledContainerOpacity: Double
    private let disabledContainerRole: MDColorRole
    private let disabledElevation: MDElevation
    private let growsLayoutToTouchTarget: Bool
    private let isPressed: Bool
    private let label: Label

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    public init(
        colors: MDComponentColors,
        shape: MDRoundedShape,
        outlineWidth: CGFloat = 1,
        disabledContainerOpacity: Double = MDDisabledOpacity.buttonContainer,
        disabledContainerRole: MDColorRole = .onSurface,
        disabledElevation: MDElevation = .level0,
        growsLayoutToTouchTarget: Bool = true,
        isPressed: Bool,
        @ViewBuilder label: () -> Label
    ) {
        self.colors = colors
        self.shape = shape
        self.outlineWidth = outlineWidth
        self.disabledContainerOpacity = disabledContainerOpacity
        self.disabledContainerRole = disabledContainerRole
        self.disabledElevation = disabledElevation
        self.growsLayoutToTouchTarget = growsLayoutToTouchTarget
        self.isPressed = isPressed
        self.label = label()
    }

    public var body: some View {
        let state = MDInteractionState(isEnabled: isEnabled, isHovered: isHovered, isFocused: isFocused, isPressed: isPressed)
        let effective = isEnabled ? colors : colors.disabled(
            containerOpacity: disabledContainerOpacity, containerRole: disabledContainerRole, elevation: disabledElevation
        )
        let layerOpacity = MDStateLayer.opacity(for: state)

        label
            .foregroundStyle(effective.content)
            .background {
                ZStack {
                    if let container = effective.container {
                        shape.fill(container)
                            .mdShadow(effective.elevation(isHovered: isHovered && isEnabled))
                    }
                    shape.fill(MDRoleStyle(colors.stateLayer, opacity: layerOpacity))
                }
            }
            .overlay {
                if let outline = effective.outline {
                    shape.strokeBorder(outline, lineWidth: outlineWidth)
                }
            }
            .onHover { isHovered = $0 }
            .mdAnimation(.stateLayer, value: state)
            .modifier(MDSurfaceTouchTarget(growsLayout: growsLayoutToTouchTarget))
    }
}

private struct MDSurfaceTouchTarget: ViewModifier {
    let growsLayout: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if growsLayout { content.mdTouchTarget() } else { content.mdTouchTargetHitAreaOnly() }
    }
}
