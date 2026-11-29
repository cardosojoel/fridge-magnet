// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-sys-shape.scss:18-67 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
import SwiftUI

/// Escala de cantos do Material 3 (`md.sys.shape.corner.*`), dez degraus.
public enum MDCorner: String, CaseIterable, Sendable {
    case none, extraSmall, small, medium, large, largeIncreased, extraLarge, extraLargeIncreased, extraExtraLarge, full

    /// Raio em pontos; `nil` para `full`, que é a cápsula (metade do lado menor).
    public var radius: CGFloat? {
        switch self {
        case .none: 0
        case .extraSmall: 4
        case .small: 8
        case .medium: 12
        case .large: 16
        case .largeIncreased: 20
        case .extraLarge: 28
        case .extraLargeIncreased: 32
        case .extraExtraLarge: 48
        case .full: nil
        }
    }

    /// Raio efetivo para um tamanho: `full` vira metade do lado menor; os demais nunca passam disso.
    public func resolvedRadius(in size: CGSize) -> CGFloat {
        let half = max(0, min(size.width, size.height)) / 2
        guard let radius else { return half }
        return min(radius, half)
    }
}

/// Quais cantos da forma são arredondados.
public enum MDCornerEdges: Sendable {
    /// Os quatro cantos.
    case all
    /// Só os dois cantos de cima; os de baixo ficam retos.
    case top
}

/// Retângulo de cantos do Material, no estilo contínuo. É `InsettableShape` para aceitar `strokeBorder`.
public struct MDRoundedShape: InsettableShape {
    public let corner: MDCorner
    public let edges: MDCornerEdges
    private var insetAmount: CGFloat

    public init(_ corner: MDCorner, edges: MDCornerEdges = .all) {
        self.init(corner, edges: edges, insetAmount: 0)
    }

    private init(_ corner: MDCorner, edges: MDCornerEdges, insetAmount: CGFloat) {
        self.corner = corner
        self.edges = edges
        self.insetAmount = insetAmount
    }

    public func path(in rect: CGRect) -> Path {
        let inner = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard inner.width > 0, inner.height > 0 else { return Path() }
        let r = innerRadius(in: inner.size)
        let bottom: CGFloat = edges == .all ? r : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: r, bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom, topTrailingRadius: r,
            style: .continuous
        ).path(in: inner)
    }

    /// Raio no retângulo já recuado. Como nas formas do SwiftUI, o recuo é subtraído do raio, para que
    /// o contorno de `strokeBorder` acompanhe a curva do fundo; a cápsula (`full`) refaz o raio pelo lado menor.
    private func innerRadius(in size: CGSize) -> CGFloat {
        guard let radius = corner.radius else { return corner.resolvedRadius(in: size) }
        return min(max(0, radius - insetAmount), min(size.width, size.height) / 2)
    }

    public func inset(by amount: CGFloat) -> MDRoundedShape {
        MDRoundedShape(corner, edges: edges, insetAmount: insetAmount + amount)
    }
}
