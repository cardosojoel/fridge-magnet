// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-sys-elevation.scss:20-31 e elevation/internal/_elevation.scss:110-115,174 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
import SwiftUI

/// Uma sombra do SwiftUI: deslocamento vertical, raio de desfoque e opacidade do preto.
public struct MDShadow: Equatable, Sendable {
    public let y: CGFloat
    public let radius: CGFloat
    public let opacity: Double

    public init(y: CGFloat, radius: CGFloat, opacity: Double) {
        self.y = y
        self.radius = radius
        self.opacity = opacity
    }
}

/// Níveis de elevação do Material 3. Uma sombra por nível: a ambiente do par do material-web
/// (opacidade 0,15; o espalhamento é descartado porque o SwiftUI não o tem; raio = desfoque CSS / 2).
/// A ambiente foi a escolhida porque cresce a cada nível; a principal repete `0 1 2 0` nos níveis 1 e 2.
public enum MDElevation: Int, CaseIterable, Sendable {
    case level0, level1, level2, level3, level4, level5

    /// Elevação em dp (0, 1, 3, 6, 8, 12).
    public var dp: CGFloat {
        switch self {
        case .level0: 0
        case .level1: 1
        case .level2: 3
        case .level3: 6
        case .level4: 8
        case .level5: 12
        }
    }

    /// Sombra do nível; `nil` no nível 0.
    public var shadow: MDShadow? {
        switch self {
        case .level0: nil
        case .level1: MDShadow(y: 1, radius: 1.5, opacity: 0.15)
        case .level2: MDShadow(y: 2, radius: 3, opacity: 0.15)
        case .level3: MDShadow(y: 4, radius: 4, opacity: 0.15)
        case .level4: MDShadow(y: 6, radius: 5, opacity: 0.15)
        case .level5: MDShadow(y: 8, radius: 6, opacity: 0.15)
        }
    }
}

extension View {
    /// Aplica a sombra do nível. A cor é preto (o papel `shadow` do Material é preto em todos os esquemas).
    /// Use só na forma de fundo, nunca no conteúdo. Nível 0 não muda nada.
    @ViewBuilder
    public func mdShadow(_ elevation: MDElevation) -> some View {
        if let shadow = elevation.shadow {
            self.shadow(
                color: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: shadow.opacity),
                radius: shadow.radius, x: 0, y: shadow.y
            )
        } else {
            self
        }
    }
}
