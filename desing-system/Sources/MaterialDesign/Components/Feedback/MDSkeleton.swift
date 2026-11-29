// Origem: sem token no Material 3 (não há componente de esqueleto em material-web). Preenchimento e pulso são decisão desta tarefa: o papel `surfaceContainerHighest` do esquema de cores e a duração/curva de `tokens/versions/latest/sass/_md-sys-motion.scss` (extraLong4 + standard), aqui em MDMotion.swift.
import SwiftUI

/// Valores do esqueleto de carregamento: blocos neutros no lugar do conteúdo que ainda não chegou.
public enum MDSkeleton {
    /// Cor dos blocos.
    public static let fill: MDColorRole = .surfaceContainerHighest
    /// Opacidade do pulso: de `from` (inicial) até `to` e de volta.
    public static let pulseOpacities: (from: Double, to: Double) = (1.0, 0.5)
    /// Duração e curva de cada ida do pulso.
    public static let pulse = MDMotionSpec(duration: .extraLong4, easing: .standard)

    /// O pulso a usar: com "Reduzir movimento" não há pulso (`nil`), os blocos ficam parados.
    public static func pulse(reduceMotion: Bool) -> MDMotionSpec? {
        MDMotionSpec.resolved(pulse, reduceMotion: reduceMotion)
    }
}

/// Bloco cinza arredondado para montar um esqueleto à mão (por exemplo, no lugar de uma imagem).
public struct MDSkeletonBlock: View {
    private let width: CGFloat?
    private let height: CGFloat
    private let corner: MDCorner

    /// `width` nulo ocupa a largura disponível.
    public init(width: CGFloat? = nil, height: CGFloat, corner: MDCorner = .small) {
        self.width = width
        self.height = height
        self.corner = corner
    }

    public var body: some View {
        MDRoundedShape(corner)
            .fill(MDRoleStyle(MDSkeleton.fill))
            .frame(maxWidth: width == nil ? .infinity : nil)
            .frame(width: width, height: height)
    }
}

private struct MDSkeletonModifier: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    func body(content: Content) -> some View {
        content
            .redacted(reason: isActive ? .placeholder : [])
            .opacity(isActive && dimmed ? MDSkeleton.pulseOpacities.to : MDSkeleton.pulseOpacities.from)
            .accessibilityHidden(isActive)
            .onChange(of: isActive, initial: true) { _, active in updatePulse(active: active) }
            .onChange(of: reduceMotion) { _, _ in updatePulse(active: isActive) }
    }

    /// Volta o bloco à opacidade cheia sem animar e, se ativo e sem "Reduzir movimento", inicia o pulso que vai e volta.
    private func updatePulse(active: Bool) {
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { dimmed = false }
        guard active, let spec = MDSkeleton.pulse(reduceMotion: reduceMotion) else { return }
        withAnimation(spec.animation.repeatForever(autoreverses: true)) { dimmed = true }
    }
}

extension View {
    /// Mostra o conteúdo como esqueleto: texto e imagens viram blocos, com pulso de opacidade (parado com
    /// "Reduzir movimento") e escondidos da acessibilidade. O app põe o rótulo de "carregando" na região.
    /// Inativo, o conteúdo fica intacto.
    ///
    /// Limitação conhecida: os blocos de texto e imagem têm o cinza de placeholder do sistema, e não
    /// `MDSkeleton.fill`. Sob `.redacted` o SwiftUI desenha o placeholder com cerca de 16% de opacidade do
    /// estilo de primeiro plano; tingir o conteúdo com `surfaceContainerHighest` (já claro) o deixaria quase
    /// invisível sobre a superfície. Só `MDSkeletonBlock` usa `MDSkeleton.fill`; use-o onde a cor do papel importar.
    public func mdSkeleton(isActive: Bool) -> some View {
        modifier(MDSkeletonModifier(isActive: isActive))
    }
}
