// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-button-small.scss:23-35,49 e _md-comp-button-{filled,tonal,outlined,text,elevated}.scss (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). Contorno com o papel `outline` (desvio deliberado do plano: 3:1 de contraste).
import SwiftUI

/// Os cinco tipos de botão do Material 3.
public enum MDButtonVariant: String, CaseIterable, Sendable {
    case filled, tonal, outlined, text, elevated

    /// Cores, contorno e elevação do botão em repouso.
    public var colors: MDComponentColors {
        switch self {
        case .filled:
            MDComponentColors(container: MDRoleStyle(.primary), content: MDRoleStyle(.onPrimary), outline: nil,
                              stateLayer: .onPrimary, elevation: .level0)
        case .tonal:
            MDComponentColors(container: MDRoleStyle(.secondaryContainer), content: MDRoleStyle(.onSecondaryContainer), outline: nil,
                              stateLayer: .onSecondaryContainer, elevation: .level0)
        case .outlined:
            MDComponentColors(container: nil, content: MDRoleStyle(.onSurfaceVariant), outline: MDRoleStyle(.outline),
                              stateLayer: .onSurfaceVariant, elevation: .level0)
        case .text:
            MDComponentColors(container: nil, content: MDRoleStyle(.primary), outline: nil,
                              stateLayer: .primary, elevation: .level0)
        case .elevated:
            MDComponentColors(container: MDRoleStyle(.surfaceContainerLow), content: MDRoleStyle(.primary), outline: nil,
                              stateLayer: .primary, elevation: .level1)
        }
    }
}

/// Medidas do botão no tamanho small (`md.comp.button.small.*`).
public enum MDButtonMetrics {
    /// Altura mínima do contêiner: cresce com a letra grande.
    public static let containerHeight: CGFloat = 40
    public static let leadingSpace: CGFloat = 16
    public static let trailingSpace: CGFloat = 16
    public static let iconSize: CGFloat = 20
    public static let iconLabelSpace: CGFloat = 8
    public static let outlineWidth: CGFloat = 1
    public static let corner: MDCorner = .full
    public static let label: MDTypeRole = .labelLarge
}

/// Estilo de botão do Material: `.buttonStyle(.md(.filled))`. O rótulo recebe a tipografia, o espaço lateral e a altura mínima.
public struct MDButtonStyle: ButtonStyle {
    private let variant: MDButtonVariant
    private let fullWidth: Bool

    public init(_ variant: MDButtonVariant, fullWidth: Bool = false) {
        self.variant = variant
        self.fullWidth = fullWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        MDInteractiveSurface(
            colors: variant.colors,
            shape: MDRoundedShape(MDButtonMetrics.corner),
            outlineWidth: MDButtonMetrics.outlineWidth,
            isPressed: configuration.isPressed
        ) {
            configuration.label
                .mdTypography(MDButtonMetrics.label)
                .padding(.leading, MDButtonMetrics.leadingSpace)
                .padding(.trailing, MDButtonMetrics.trailingSpace)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: MDButtonMetrics.containerHeight)
        }
    }
}

extension ButtonStyle where Self == MDButtonStyle {
    /// Atalho: `.buttonStyle(.md(.filled))`.
    public static func md(_ variant: MDButtonVariant, fullWidth: Bool = false) -> MDButtonStyle {
        MDButtonStyle(variant, fullWidth: fullWidth)
    }
}

/// Rótulo de botão: ícone opcional de 20 e espaço de 8 antes do texto. O texto entra como parâmetro.
public struct MDButtonLabel: View {
    private let title: String
    private let systemImage: String?
    @ScaledMetric(relativeTo: .subheadline) private var iconSize = MDButtonMetrics.iconSize

    public init(title: String, systemImage: String? = nil) {
        self.title = title
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: MDButtonMetrics.iconLabelSpace) {
            if let systemImage {
                Image(systemName: systemImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: iconSize, height: iconSize)
                    .accessibilityHidden(true)
            }
            Text(verbatim: title)
        }
    }
}
