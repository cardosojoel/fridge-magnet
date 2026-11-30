// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-sys-motion.scss:19-67,107 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). `emphasized` repete `standard`, como a aproximação da web (linha 107).
import SwiftUI

/// Durações do Material 3 (`md.sys.motion.duration.*`).
public enum MDDuration: String, CaseIterable, Sendable {
    case short1, short2, short3, short4
    case medium1, medium2, medium3, medium4
    case long1, long2, long3, long4
    case extraLong1, extraLong2, extraLong3, extraLong4

    /// Duração em segundos.
    public var seconds: Double {
        switch self {
        case .short1: 0.05
        case .short2: 0.10
        case .short3: 0.15
        case .short4: 0.20
        case .medium1: 0.25
        case .medium2: 0.30
        case .medium3: 0.35
        case .medium4: 0.40
        case .long1: 0.45
        case .long2: 0.50
        case .long3: 0.55
        case .long4: 0.60
        case .extraLong1: 0.70
        case .extraLong2: 0.80
        case .extraLong3: 0.90
        case .extraLong4: 1.00
        }
    }
}

/// Curva de Bézier cúbica (pontos de controle x1,y1 e x2,y2).
public struct MDEasing: Equatable, Sendable {
    public let x1: Double
    public let y1: Double
    public let x2: Double
    public let y2: Double

    public init(x1: Double, y1: Double, x2: Double, y2: Double) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }

    public static let standard = MDEasing(x1: 0.2, y1: 0, x2: 0, y2: 1)
    public static let standardAccelerate = MDEasing(x1: 0.3, y1: 0, x2: 1, y2: 1)
    public static let standardDecelerate = MDEasing(x1: 0, y1: 0, x2: 0, y2: 1)
    /// Aproximação da web: igual a `standard`.
    public static let emphasized = standard
    public static let emphasizedAccelerate = MDEasing(x1: 0.3, y1: 0, x2: 0.8, y2: 0.15)
    public static let emphasizedDecelerate = MDEasing(x1: 0.05, y1: 0.7, x2: 0.1, y2: 1)
    public static let legacy = MDEasing(x1: 0.4, y1: 0, x2: 0.2, y2: 1)
    public static let legacyAccelerate = MDEasing(x1: 0.4, y1: 0, x2: 1, y2: 1)
    public static let legacyDecelerate = MDEasing(x1: 0, y1: 0, x2: 0.2, y2: 1)
    public static let linear = MDEasing(x1: 0, y1: 0, x2: 1, y2: 1)
}

/// Duração mais curva de uma animação do pacote.
public struct MDMotionSpec: Equatable, Sendable {
    public let duration: MDDuration
    public let easing: MDEasing

    public init(duration: MDDuration, easing: MDEasing) {
        self.duration = duration
        self.easing = easing
    }

    /// Animação do SwiftUI equivalente.
    public var animation: Animation {
        .timingCurve(easing.x1, easing.y1, easing.x2, easing.y2, duration: duration.seconds)
    }

    /// Troca da camada de estado (passar o mouse, pressionar, focar): short2 + standard.
    public static let stateLayer = MDMotionSpec(duration: .short2, easing: .standard)
    /// Aparecimento do indicador (seleção de navegação, marca de seleção): medium2 + emphasizedDecelerate.
    public static let indicator = MDMotionSpec(duration: .medium2, easing: .emphasizedDecelerate)

    /// Com "Reduzir movimento" ligado não há animação (`nil`); caso contrário devolve a própria especificação.
    public static func resolved(_ spec: MDMotionSpec, reduceMotion: Bool) -> MDMotionSpec? {
        reduceMotion ? nil : spec
    }
}

private struct MDAnimationModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let spec: MDMotionSpec
    let value: V

    func body(content: Content) -> some View {
        content.animation(MDMotionSpec.resolved(spec, reduceMotion: reduceMotion)?.animation, value: value)
    }
}

extension View {
    /// Anima as mudanças de `value` com a especificação; com "Reduzir movimento" ligado a troca é instantânea.
    public func mdAnimation<V: Equatable>(_ spec: MDMotionSpec, value: V) -> some View {
        modifier(MDAnimationModifier(spec: spec, value: value))
    }
}
