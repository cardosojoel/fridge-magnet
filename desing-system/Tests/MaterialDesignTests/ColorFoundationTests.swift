import Testing
import SwiftUI
@testable import MaterialDesign

extension MDColorScheme {
    /// Papel de índice i vale UInt32(i + 1), na ordem de MDColorRole.allCases.
    static func fixtureNumberedByRole() -> MDColorScheme {
        MDColorScheme(
            primary: 1, onPrimary: 2, primaryContainer: 3, onPrimaryContainer: 4, secondary: 5, onSecondary: 6,
            secondaryContainer: 7, onSecondaryContainer: 8, tertiary: 9, onTertiary: 10, tertiaryContainer: 11, onTertiaryContainer: 12,
            error: 13, onError: 14, errorContainer: 15, onErrorContainer: 16, surface: 17, surfaceDim: 18,
            surfaceBright: 19, surfaceContainerLowest: 20, surfaceContainerLow: 21, surfaceContainer: 22, surfaceContainerHigh: 23, surfaceContainerHighest: 24,
            onSurface: 25, surfaceVariant: 26, onSurfaceVariant: 27, outline: 28, outlineVariant: 29, inverseSurface: 30,
            inverseOnSurface: 31, inversePrimary: 32, scrim: 33, shadow: 34
        )
    }
}

@Suite struct ColorFoundationTests {
    @Test func thereAreThirtyFourRolesInOrder() {
        #expect(MDColorRole.allCases.count == 34)
        #expect(MDColorRole.allCases.first == .primary)
        #expect(MDColorRole.allCases.last == .shadow)
        #expect(MDColorRole.onSurfaceVariant.rawValue == "onSurfaceVariant")
    }
    @Test func subscriptReturnsEachRolesOwnValue() {
        let scheme = MDColorScheme.fixtureNumberedByRole()
        for (index, role) in MDColorRole.allCases.enumerated() {
            #expect(scheme[role] == UInt32(index + 1), "\(role)")
        }
    }
    @Test func luminanceExtremes() {
        #expect(abs(MDContrast.relativeLuminance(0xFFFFFF) - 1) < 0.0005)
        #expect(MDContrast.relativeLuminance(0x000000) == 0)
    }
    static let wcagRows: [(a: UInt32, b: UInt32, ratio: Double)] = [
        (0xFFFFFF, 0x000000, 21.0), (0x777777, 0xFFFFFF, 4.4781), (0x6750A4, 0xFFFFFF, 6.4412),
        (0xCAC4D0, 0xFEF7FF, 1.6206), (0x1D1B20, 0xFEF7FF, 16.2313),
    ]
    @Test(arguments: wcagRows) func ratioMatchesWCAG(row: (a: UInt32, b: UInt32, ratio: Double)) {
        #expect(abs(MDContrast.ratio(row.a, row.b) - row.ratio) < 0.0005)
        #expect(MDContrast.ratio(row.a, row.b) == MDContrast.ratio(row.b, row.a))
    }
    @Test func ratioOfSameColorIsOne() { #expect(MDContrast.ratio(0x0D47A1, 0x0D47A1) == 1) }
    @Test func thresholdsFollowTheDesign() {
        #expect(MDContrast.textMinimum == 4.5)
        #expect(MDContrast.textMinimumHighContrast == 7.0)
        #expect(MDContrast.controlOutlineMinimum == 3.0)
    }
    @Test func hexBecomesSRGBColor() {
        let c = Color(mdHex: 0x336699, opacity: 0.5).resolve(in: EnvironmentValues()).cgColor.components!
        #expect(abs(c[0] - 0.2) < 0.002 && abs(c[1] - 0.4) < 0.002 && abs(c[2] - 0.6) < 0.002 && abs(c[3] - 0.5) < 0.002)
    }
    @Test func themesCarryTheirSeeds() {
        #expect(MDTheme.allCases == [.blue, .pink])
        #expect(MDTheme.blue.seed == 0x0D47A1 && MDTheme.pink.seed == 0xE91E63)
        #expect(MDTheme.defaultTheme == .blue && MDTheme.pink.rawValue == "pink")
    }
}

