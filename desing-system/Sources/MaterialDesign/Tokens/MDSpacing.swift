// Origem: grade de 4 pontos do desenho do pacote (docs/superpowers/specs/2026-11-29-material-design-system-design.md), não vem de token do material-web. Valores em pontos.
import CoreGraphics

/// Espaçamentos em múltiplos de 4.
public enum MDSpacing {
    public static let s4: CGFloat = 4
    public static let s8: CGFloat = 8
    public static let s12: CGFloat = 12
    public static let s16: CGFloat = 16
    public static let s24: CGFloat = 24
    public static let s32: CGFloat = 32
    public static let s48: CGFloat = 48
    public static let s64: CGFloat = 64

    /// Todos os degraus, em ordem crescente.
    public static let scale: [CGFloat] = [s4, s8, s12, s16, s24, s32, s48, s64]
}
