// Origem: material-components/material-web, commit 875a8b6b8827de2efdd51fc0c387c90b9954404a, tokens/versions/latest/sass/_md-sys-typescale.scss:20-451 e _md-ref-typeface.scss:23-27 (Material 3, 34.0.21), Apache-2.0. Valores convertidos para Swift (1 px = 1 pt).
// O estilo de texto da Apple (`textStyle`) que rege a escala não vem de token: é decisão deste pacote,
// aproximada por papel e tamanho. Tracking fica em 0 (o da fonte do sistema).
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Pesos de fonte do Material (400, 500, 700), traduzidos para o peso do sistema.
public enum MDFontWeight: Int, CaseIterable, Sendable {
    case regular = 400
    case medium = 500
    case bold = 700

    /// Peso equivalente no SwiftUI.
    public var fontWeight: Font.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .bold: .bold
        }
    }
}

/// Tamanho e entrelinha já escalados para o tamanho de letra escolhido pela pessoa.
public struct MDTypeMetrics: Equatable, Sendable {
    public let size: CGFloat
    public let lineSpacing: CGFloat

    public init(size: CGFloat, lineSpacing: CGFloat) {
        self.size = size
        self.lineSpacing = lineSpacing
    }
}

/// Um estilo tipográfico: tamanho, altura de linha e peso dos tokens, mais o estilo de texto da Apple
/// que define como o tamanho cresce com a letra grande.
public struct MDTypeStyle: Equatable, Sendable {
    public let size: CGFloat
    public let lineHeight: CGFloat
    public let weight: MDFontWeight
    public let textStyle: Font.TextStyle

    public init(size: CGFloat, lineHeight: CGFloat, weight: MDFontWeight, textStyle: Font.TextStyle) {
        self.size = size
        self.lineHeight = lineHeight
        self.weight = weight
        self.textStyle = textStyle
    }

    /// Medidas para um tamanho já escalado. A altura de linha do token cresce na mesma proporção do
    /// tamanho; como o SwiftUI soma a entrelinha à altura natural da fonte (maior que o tamanho em
    /// pontos), a entrelinha é a altura de linha escalada menos essa altura natural, nunca negativa.
    public func metrics(scaledSize: CGFloat, naturalLineHeight: CGFloat) -> MDTypeMetrics {
        let scaledLineHeight = scaledSize * lineHeight / size
        return MDTypeMetrics(size: scaledSize, lineSpacing: max(0, scaledLineHeight - naturalLineHeight))
    }

    /// Medidas para um tamanho já escalado, usando a altura natural da fonte do sistema nesse tamanho e peso.
    public func metrics(scaledSize: CGFloat) -> MDTypeMetrics {
        metrics(
            scaledSize: scaledSize,
            naturalLineHeight: MDSystemFont.naturalLineHeight(size: scaledSize, weight: weight)
        )
    }
}

/// Os 15 papéis tipográficos do Material 3.
public enum MDTypeRole: String, CaseIterable, Sendable {
    case displayLarge, displayMedium, displaySmall
    case headlineLarge, headlineMedium, headlineSmall
    case titleLarge, titleMedium, titleSmall
    case bodyLarge, bodyMedium, bodySmall
    case labelLarge, labelMedium, labelSmall

    /// Valores do papel (tamanho, altura de linha, peso e estilo de texto da Apple).
    public var style: MDTypeStyle {
        switch self {
        case .displayLarge: MDTypeStyle(size: 57, lineHeight: 64, weight: .regular, textStyle: .largeTitle)
        case .displayMedium: MDTypeStyle(size: 45, lineHeight: 52, weight: .regular, textStyle: .largeTitle)
        case .displaySmall: MDTypeStyle(size: 36, lineHeight: 44, weight: .regular, textStyle: .largeTitle)
        case .headlineLarge: MDTypeStyle(size: 32, lineHeight: 40, weight: .regular, textStyle: .largeTitle)
        case .headlineMedium: MDTypeStyle(size: 28, lineHeight: 36, weight: .regular, textStyle: .title)
        case .headlineSmall: MDTypeStyle(size: 24, lineHeight: 32, weight: .regular, textStyle: .title2)
        case .titleLarge: MDTypeStyle(size: 22, lineHeight: 28, weight: .regular, textStyle: .title2)
        case .titleMedium: MDTypeStyle(size: 16, lineHeight: 24, weight: .medium, textStyle: .headline)
        case .titleSmall: MDTypeStyle(size: 14, lineHeight: 20, weight: .medium, textStyle: .subheadline)
        case .bodyLarge: MDTypeStyle(size: 16, lineHeight: 24, weight: .regular, textStyle: .body)
        case .bodyMedium: MDTypeStyle(size: 14, lineHeight: 20, weight: .regular, textStyle: .subheadline)
        case .bodySmall: MDTypeStyle(size: 12, lineHeight: 16, weight: .regular, textStyle: .footnote)
        case .labelLarge: MDTypeStyle(size: 14, lineHeight: 20, weight: .medium, textStyle: .subheadline)
        case .labelMedium: MDTypeStyle(size: 12, lineHeight: 16, weight: .medium, textStyle: .footnote)
        case .labelSmall: MDTypeStyle(size: 11, lineHeight: 16, weight: .medium, textStyle: .caption)
        }
    }
}

/// Altura natural de linha (sem entrelinha extra) da fonte do sistema, a mesma que o SwiftUI usa.
enum MDSystemFont {
    static func naturalLineHeight(size: CGFloat, weight: MDFontWeight) -> CGFloat {
        #if canImport(UIKit)
        return UIFont.systemFont(ofSize: size, weight: weight.platformWeight).lineHeight
        #else
        let font = NSFont.systemFont(ofSize: size, weight: weight.platformWeight)
        return font.ascender - font.descender + font.leading
        #endif
    }
}

#if canImport(UIKit)
extension MDFontWeight {
    fileprivate var platformWeight: UIFont.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .bold: .bold
        }
    }
}
#else
extension MDFontWeight {
    fileprivate var platformWeight: NSFont.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .bold: .bold
        }
    }
}
#endif

private struct MDTypographyModifier: ViewModifier {
    private let style: MDTypeStyle
    @ScaledMetric private var scaledSize: CGFloat

    init(role: MDTypeRole) {
        let style = role.style
        self.style = style
        _scaledSize = ScaledMetric(wrappedValue: style.size, relativeTo: style.textStyle)
    }

    func body(content: Content) -> some View {
        let metrics = style.metrics(scaledSize: scaledSize)
        content
            .font(.system(size: metrics.size, weight: style.weight.fontWeight))
            .lineSpacing(metrics.lineSpacing)
    }
}

extension View {
    /// Aplica um papel tipográfico do Material: tamanho que acompanha a letra grande, entrelinha
    /// proporcional e tracking 0.
    public func mdTypography(_ role: MDTypeRole) -> some View {
        modifier(MDTypographyModifier(role: role))
    }
}
