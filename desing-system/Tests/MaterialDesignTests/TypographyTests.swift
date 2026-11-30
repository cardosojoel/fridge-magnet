import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct TypographyTests {
    static let rows: [(role: MDTypeRole, size: CGFloat, lineHeight: CGFloat, weight: MDFontWeight, textStyle: Font.TextStyle)] = [
        (.displayLarge, 57, 64, .regular, .largeTitle), (.displayMedium, 45, 52, .regular, .largeTitle),
        (.displaySmall, 36, 44, .regular, .largeTitle), (.headlineLarge, 32, 40, .regular, .largeTitle),
        (.headlineMedium, 28, 36, .regular, .title), (.headlineSmall, 24, 32, .regular, .title2),
        (.titleLarge, 22, 28, .regular, .title2), (.titleMedium, 16, 24, .medium, .headline),
        (.titleSmall, 14, 20, .medium, .subheadline), (.bodyLarge, 16, 24, .regular, .body),
        (.bodyMedium, 14, 20, .regular, .subheadline), (.bodySmall, 12, 16, .regular, .footnote),
        (.labelLarge, 14, 20, .medium, .subheadline), (.labelMedium, 12, 16, .medium, .footnote),
        (.labelSmall, 11, 16, .medium, .caption),
    ]
    @Test func fifteenRoles() { #expect(MDTypeRole.allCases.count == 15) }
    @Test(arguments: rows) func typeScaleMatchesMaterial(row: (role: MDTypeRole, size: CGFloat, lineHeight: CGFloat, weight: MDFontWeight, textStyle: Font.TextStyle)) {
        let s = row.role.style
        #expect(s.size == row.size && s.lineHeight == row.lineHeight && s.weight == row.weight && s.textStyle == row.textStyle)
    }
    @Test func weightsAreMaterialNumbers() {
        #expect(MDFontWeight.regular.rawValue == 400 && MDFontWeight.medium.rawValue == 500 && MDFontWeight.bold.rawValue == 700)
        #expect(MDFontWeight.medium.fontWeight == .medium)
    }
    @Test func spacingIsScaledLineHeightMinusNaturalHeight() {
        // bodyLarge: altura de linha 24; fonte com altura natural 19 -> entrelinha 5 no tamanho base.
        #expect(MDTypeRole.bodyLarge.style.metrics(scaledSize: 16, naturalLineHeight: 19) == MDTypeMetrics(size: 16, lineSpacing: 5))
        // Letra grande: a altura de linha escala junto (16 -> 32 dobra 24 para 48).
        #expect(MDTypeRole.bodyLarge.style.metrics(scaledSize: 32, naturalLineHeight: 38) == MDTypeMetrics(size: 32, lineSpacing: 10))
        #expect(MDTypeRole.labelSmall.style.metrics(scaledSize: 22, naturalLineHeight: 26) == MDTypeMetrics(size: 22, lineSpacing: 6))
    }
    @Test func spacingNeverGoesNegative() {
        // displayLarge: altura natural da fonte (67) já passa do token (64); a entrelinha fica em 0.
        #expect(MDTypeRole.displayLarge.style.metrics(scaledSize: 57, naturalLineHeight: 67).lineSpacing == 0)
    }
    @Test(arguments: MDTypeRole.allCases) func renderedLineHeightMatchesMaterialToken(role: MDTypeRole) {
        // Altura real da linha = altura natural da fonte do sistema + entrelinha. No tamanho padrão tem de
        // dar a altura de linha do token; só passa dela quando a própria fonte já é mais alta que o token.
        let s = role.style
        let natural = MDSystemFont.naturalLineHeight(size: s.size, weight: s.weight)
        let rendered = natural + s.metrics(scaledSize: s.size).lineSpacing
        if natural <= s.lineHeight {
            #expect(abs(rendered - s.lineHeight) < 0.001)
        } else {
            #expect(abs(rendered - natural) < 0.001)
        }
    }
    @Test(arguments: [1.0, 1.3, 2.0]) func scaledRenderedLineHeightKeepsProportion(factor: CGFloat) {
        let s = MDTypeRole.bodyLarge.style
        let size = s.size * factor
        let natural = MDSystemFont.naturalLineHeight(size: size, weight: s.weight)
        let rendered = natural + s.metrics(scaledSize: size).lineSpacing
        #expect(abs(rendered - s.lineHeight * factor) < 0.001)
    }
    @MainActor @Test func modifierAppliesToAnyView() { _ = Text(verbatim: "x").mdTypography(.labelLarge) }
}
