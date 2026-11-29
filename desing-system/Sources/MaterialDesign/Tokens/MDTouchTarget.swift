// Origem: alvo de toque mínimo do desenho do pacote (48 no iOS/iPadOS, 36 no macOS), não vem de token do material-web. Valores em pontos.
import SwiftUI

/// Tamanho mínimo da área tocável.
public enum MDTouchTarget {
    /// 48 no iOS, 36 no macOS.
    public static func minimum(for platform: MDPlatform) -> CGFloat {
        switch platform {
        case .iOS: 48
        case .macOS: 36
        }
    }

    /// Mínimo da plataforma em que o pacote foi compilado.
    public static var minimum: CGFloat { minimum(for: .current) }

    /// Quanto a área tocável precisa passar do desenho, de cada lado, para chegar ao mínimo: largura e altura.
    /// Zero no eixo que já tem o mínimo.
    public static func hitOutsets(for size: CGSize, minimum: CGFloat) -> CGSize {
        CGSize(width: max(0, (minimum - size.width) / 2), height: max(0, (minimum - size.height) / 2))
    }
}

extension View {
    /// Garante a área tocável mínima sem mudar o desenho. Aplique por fora do desenho do controle.
    public func mdTouchTarget() -> some View {
        let m = MDTouchTarget.minimum
        return frame(minWidth: m, minHeight: m).contentShape(Rectangle())
    }
}

/// Retângulo que passa do quadro por `dx` dos lados e `dy` de cima e de baixo.
private struct MDOutsetRectangle: Shape {
    let dx: CGFloat
    let dy: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: -dx, dy: -dy))
    }
}

private struct MDTouchTargetHitArea: ViewModifier {
    @State private var size: CGSize = .zero

    func body(content: Content) -> some View {
        let o = MDTouchTarget.hitOutsets(for: size, minimum: MDTouchTarget.minimum)
        content
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .contentShape(MDOutsetRectangle(dx: o.width, dy: o.height))
    }
}

extension View {
    /// Amplia só a área tocável até o mínimo da plataforma: o layout e o desenho continuam do tamanho que têm.
    /// Use onde o controle fica junto de outros (conjunto de chips), em que o `mdTouchTarget()` empurraria os vizinhos.
    public func mdTouchTargetHitAreaOnly() -> some View {
        modifier(MDTouchTargetHitArea())
    }
}
