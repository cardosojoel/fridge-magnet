// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-comp-progress-indicator.scss:38,40,46,48 e tokens/versions/latest/sass/_md-comp-progress-indicator-circular.scss:19,25,43,45 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt). `indeterminateSweep` e `rotationPeriod` não têm token: decisão desta tarefa.
import SwiftUI

/// Medidas e papéis de cor do indicador de progresso circular (`md.comp.progress-indicator.circular.*`).
public enum MDCircularProgressMetrics {
    /// Diâmetro externo (`size`, L25).
    public static let size: CGFloat = 40
    /// Espessura do traço do indicador e da trilha (`active-indicator-thickness` L19, `track-thickness` L45).
    public static let thickness: CGFloat = 4
    /// Folga entre o indicador e a trilha (`track-active-indicator-space`, L43).
    public static let trackGap: CGFloat = 4
    /// Cor do indicador (`active-indicator-color`, `_md-comp-progress-indicator.scss` L38).
    public static let indicator: MDColorRole = .primary
    /// Cor da trilha (`track-color`, `_md-comp-progress-indicator.scss` L46).
    public static let track: MDColorRole = .secondaryContainer
    /// Fração da volta que o arco indeterminado cobre. Sem token: decisão desta tarefa.
    public static let indeterminateSweep: Double = 0.25
    /// Tempo de uma volta do arco indeterminado (linear). Sem token: decisão desta tarefa.
    public static let rotationPeriod: MDDuration = .extraLong4
    /// Opacidade mínima do esmaecimento usado no lugar da rotação com "Reduzir movimento". Sem token: decisão desta tarefa.
    static let reducedMotionMinimumOpacity: Double = 0.38
}

/// Trechos do círculo, em fração da volta (0 é o topo, sentido horário), que o indicador e a trilha ocupam.
public struct MDProgressSegments: Equatable, Sendable {
    public let indicator: ClosedRange<Double>?
    public let track: ClosedRange<Double>?

    public init(indicator: ClosedRange<Double>?, track: ClosedRange<Double>?) {
        self.indicator = indicator
        self.track = track
    }
}

/// Conta pura dos trechos do círculo de progresso.
public enum MDCircularProgressGeometry {
    /// Folga entre indicador e trilha como fração da volta, medida na linha central do traço
    /// (circunferência `π × (size − thickness)`). As pontas são redondas e avançam meia espessura
    /// cada uma, então a distância entre os centros é `gap + thickness`.
    public static func gapFraction(size: CGFloat, thickness: CGFloat, gap: CGFloat) -> Double {
        Double(gap + thickness) / (Double.pi * Double(size - thickness))
    }

    /// Trechos para uma fração concluída. A fração é presa em 0…1 e `NaN` vale 0.
    /// 0 só tem trilha (volta inteira); 1 só tem indicador; no meio o indicador vai de 0 a `f` e a
    /// trilha de `f + folga` a `1 − folga`, ou some quando esse trecho não cabe.
    public static func segments(
        fraction: Double,
        size: CGFloat = MDCircularProgressMetrics.size,
        thickness: CGFloat = MDCircularProgressMetrics.thickness,
        gap: CGFloat = MDCircularProgressMetrics.trackGap
    ) -> MDProgressSegments {
        let f = fraction.isNaN ? 0 : min(max(fraction, 0), 1)
        if f == 0 { return MDProgressSegments(indicator: nil, track: 0...1) }
        if f == 1 { return MDProgressSegments(indicator: 0...1, track: nil) }
        let g = gapFraction(size: size, thickness: thickness, gap: gap)
        let track: ClosedRange<Double>? = f + g < 1 - g ? (f + g)...(1 - g) : nil
        return MDProgressSegments(indicator: 0...f, track: track)
    }

    /// Trechos do estado indeterminado: só o arco do indicador, sem trilha (no Material o circular
    /// indeterminado tem trilha transparente). O arco cobre `indeterminateSweep` da volta.
    static func indeterminateSegments(
        sweep: Double = MDCircularProgressMetrics.indeterminateSweep
    ) -> MDProgressSegments {
        let s = sweep.isNaN ? 0 : min(max(sweep, 0), 1)
        return MDProgressSegments(indicator: s > 0 ? 0...s : nil, track: nil)
    }
}

/// Tempo do movimento do arco indeterminado, em funções puras de um instante.
enum MDCircularProgressMotion {
    /// Posição na volta (0…1) no instante `time`, linear.
    static func rotation(at time: TimeInterval, period: TimeInterval) -> Double {
        guard period > 0 else { return 0 }
        let phase = time.truncatingRemainder(dividingBy: period) / period
        return phase < 0 ? phase + 1 : phase
    }

    /// Opacidade no instante `time`: um ciclo completo 1 → mínimo → 1 a cada `period`.
    static func fade(at time: TimeInterval, period: TimeInterval, minimum: Double) -> Double {
        let phase = rotation(at: time, period: period)
        let wave = (1 + cos(2 * Double.pi * phase)) / 2   // 1 → 0 → 1
        return minimum + (1 - minimum) * wave
    }
}

private struct MDProgressArc: View {
    let range: ClosedRange<Double>
    let role: MDColorRole

    var body: some View {
        Circle()
            .trim(from: range.lowerBound, to: range.upperBound)
            .stroke(
                MDRoleStyle(role),
                style: StrokeStyle(lineWidth: MDCircularProgressMetrics.thickness, lineCap: .round)
            )
    }
}

private struct MDProgressRing: View {
    let segments: MDProgressSegments
    var indicatorRole: MDColorRole = MDCircularProgressMetrics.indicator

    var body: some View {
        ZStack {
            if let track = segments.track {
                MDProgressArc(range: track, role: MDCircularProgressMetrics.track)
            }
            if let indicator = segments.indicator {
                MDProgressArc(range: indicator, role: indicatorRole)
            }
        }
        .padding(MDCircularProgressMetrics.thickness / 2)
        .rotationEffect(.degrees(-90))   // começa no topo
        .frame(width: MDCircularProgressMetrics.size, height: MDCircularProgressMetrics.size)
    }
}

private struct MDCircularProgressBody: View {
    let fraction: Double?
    let indicatorRole: MDColorRole
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let fraction {
            MDProgressRing(segments: MDCircularProgressGeometry.segments(fraction: fraction), indicatorRole: indicatorRole)
        } else {
            indeterminate
        }
    }

    private var indeterminate: some View {
        let sweep = MDCircularProgressGeometry.indeterminateSegments()
        let period = MDCircularProgressMetrics.rotationPeriod.seconds
        return TimelineView(.animation) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            if reduceMotion {
                MDProgressRing(segments: sweep, indicatorRole: indicatorRole)
                    .opacity(MDCircularProgressMotion.fade(
                        at: time, period: period, minimum: MDCircularProgressMetrics.reducedMotionMinimumOpacity))
            } else {
                MDProgressRing(segments: sweep, indicatorRole: indicatorRole)
                    .rotationEffect(.degrees(360 * MDCircularProgressMotion.rotation(at: time, period: period)))
            }
        }
    }
}

/// Estilo circular do Material para `ProgressView`. Com valor, desenha o progresso com trilha; sem valor, gira só o arco do indicador, sem trilha.
/// A acessibilidade (valor e rótulo) vem do `ProgressView`. O indicador usa `primary`; sobre um fundo que não é do esquema
/// (o botão preto e branco da Apple, por exemplo) passe o papel que contrasta com ele, como `.inverseOnSurface`.
public struct MDCircularProgressStyle: ProgressViewStyle {
    /// Papel de cor do arco do indicador.
    public let indicator: MDColorRole

    public init(indicator: MDColorRole = MDCircularProgressMetrics.indicator) {
        self.indicator = indicator
    }

    public func makeBody(configuration: Configuration) -> some View {
        MDCircularProgressBody(fraction: configuration.fractionCompleted, indicatorRole: indicator)
    }
}

extension ProgressViewStyle where Self == MDCircularProgressStyle {
    /// `ProgressView().progressViewStyle(.mdCircular)`.
    public static var mdCircular: MDCircularProgressStyle { MDCircularProgressStyle() }

    /// Com o indicador num papel de cor próprio: `ProgressView().progressViewStyle(.mdCircular(indicator: .inverseOnSurface))`.
    public static func mdCircular(indicator: MDColorRole) -> MDCircularProgressStyle {
        MDCircularProgressStyle(indicator: indicator)
    }
}
