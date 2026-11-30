import Foundation

/// Razão de contraste da WCAG 2.x entre duas cores `0xRRGGBB`.
public enum MDContrast {
    /// Mínimo para texto comum (WCAG AA).
    public static let textMinimum: Double = 4.5
    /// Mínimo para texto no modo de alto contraste (WCAG AAA).
    public static let textMinimumHighContrast: Double = 7.0
    /// Mínimo para o contorno de um controle interativo (WCAG 1.4.11).
    public static let controlOutlineMinimum: Double = 3.0

    /// Luminância relativa da WCAG 2.x, de 0 (preto) a 1 (branco).
    public static func relativeLuminance(_ hex: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let channel = Double((hex >> shift) & 0xFF) / 255
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }

    /// Razão de contraste, de 1 (iguais) a 21 (preto sobre branco). Não depende da ordem dos argumentos.
    public static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let la = relativeLuminance(a)
        let lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}
