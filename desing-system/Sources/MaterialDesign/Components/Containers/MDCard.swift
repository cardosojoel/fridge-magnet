// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-elevated-card.scss:29,31,35, _md-comp-filled-card.scss:29,31,35, _md-comp-outlined-card.scss:29,31,33,37 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). Espaço interno 16: material-components-android/docs/components/Card.md:198; distância entre cartões 8: Card.md:56.
import SwiftUI

/// As três variantes de cartão do Material 3.
public enum MDCardVariant: String, CaseIterable, Sendable {
    case elevated, filled, outlined

    /// Papel de cor do contêiner.
    public var container: MDColorRole {
        switch self {
        case .elevated: .surfaceContainerLow
        case .filled: .surfaceContainerHighest
        case .outlined: .surface
        }
    }

    /// Nível de elevação em repouso.
    public var elevation: MDElevation {
        switch self {
        case .elevated: .level1
        case .filled, .outlined: .level0
        }
    }

    /// Papel de cor do contorno; só o cartão outlined tem.
    public var outline: MDColorRole? {
        switch self {
        case .outlined: .outlineVariant
        case .elevated, .filled: nil
        }
    }
}

/// Medidas do cartão.
public enum MDCardMetrics {
    /// Espaço interno padrão.
    public static let padding: CGFloat = 16
    /// Espessura do contorno do cartão outlined.
    public static let outlineWidth: CGFloat = 1
    /// Distância recomendada entre cartões.
    public static let spacingBetweenCards: CGFloat = 8
    /// Canto do cartão.
    public static let corner: MDCorner = .medium
}

/// Cartão opaco do Material: fundo por papel de cor, sombra só na forma e conteúdo recortado nela.
/// Use `padding: 0` para uma foto de borda a borda.
public struct MDCard<Content: View>: View {
    private let variant: MDCardVariant
    private let padding: CGFloat
    private let content: Content

    public init(_ variant: MDCardVariant = .filled, padding: CGFloat = MDCardMetrics.padding, @ViewBuilder content: () -> Content) {
        self.variant = variant
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let shape = MDRoundedShape(MDCardMetrics.corner)
        content
            .padding(padding)
            .background {
                shape.fill(MDRoleStyle(variant.container))
                    .mdShadow(variant.elevation)
            }
            .clipShape(shape)
            .overlay {
                if let outline = variant.outline {
                    shape.strokeBorder(MDRoleStyle(outline), lineWidth: MDCardMetrics.outlineWidth)
                }
            }
    }
}
