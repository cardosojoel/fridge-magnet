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
}

extension View {
    /// Garante a área tocável mínima sem mudar o desenho. Aplique por fora do desenho do controle.
    public func mdTouchTarget() -> some View {
        let m = MDTouchTarget.minimum
        return frame(minWidth: m, minHeight: m).contentShape(Rectangle())
    }
}
