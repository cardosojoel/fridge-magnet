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
    @Test func lineSpacingIsLineHeightMinusSize() {
        #expect(MDTypeRole.bodyLarge.style.lineSpacing == 8)
        #expect(MDTypeRole.labelSmall.style.lineSpacing == 5)
    }
    @Test func scaledMetricsKeepProportion() {   // Review Focus 2
        #expect(MDTypeRole.bodyLarge.style.metrics(scaledSize: 16) == MDTypeMetrics(size: 16, lineSpacing: 8))
        #expect(MDTypeRole.bodyLarge.style.metrics(scaledSize: 32) == MDTypeMetrics(size: 32, lineSpacing: 16))
        #expect(MDTypeRole.labelSmall.style.metrics(scaledSize: 22) == MDTypeMetrics(size: 22, lineSpacing: 10))
    }
    @MainActor @Test func modifierAppliesToAnyView() { _ = Text(verbatim: "x").mdTypography(.labelLarge) }
}
