import Foundation
import Testing
@testable import MaterialDesign

struct SchemeCase: Sendable, CustomTestStringConvertible {
    let name: String; let scheme: MDColorScheme; let theme: MDTheme; let dark: Bool; let highContrast: Bool
    var testDescription: String { name }
}
let allSchemeCases: [SchemeCase] = [
    .init(name: "blueLight", scheme: .blueLight, theme: .blue, dark: false, highContrast: false),
    .init(name: "blueDark", scheme: .blueDark, theme: .blue, dark: true, highContrast: false),
    .init(name: "blueLightHighContrast", scheme: .blueLightHighContrast, theme: .blue, dark: false, highContrast: true),
    .init(name: "blueDarkHighContrast", scheme: .blueDarkHighContrast, theme: .blue, dark: true, highContrast: true),
    .init(name: "pinkLight", scheme: .pinkLight, theme: .pink, dark: false, highContrast: false),
    .init(name: "pinkDark", scheme: .pinkDark, theme: .pink, dark: true, highContrast: false),
    .init(name: "pinkLightHighContrast", scheme: .pinkLightHighContrast, theme: .pink, dark: false, highContrast: true),
    .init(name: "pinkDarkHighContrast", scheme: .pinkDarkHighContrast, theme: .pink, dark: true, highContrast: true),
]
let usedSurfaces: [MDColorRole] = [.surface, .surfaceContainerLow, .surfaceContainer, .surfaceContainerHighest]
let textOnSurfacePairs: [(MDColorRole, MDColorRole)] =
    [MDColorRole.onSurface, .onSurfaceVariant, .primary, .error].flatMap { t in usedSurfaces.map { (t, $0) } }
    + [(.secondary, .surface), (.secondary, .surfaceContainer)]
let onColorPairs: [(MDColorRole, MDColorRole)] = [
    (.onPrimary, .primary), (.onPrimaryContainer, .primaryContainer), (.onSecondary, .secondary),
    (.onSecondaryContainer, .secondaryContainer), (.onTertiary, .tertiary), (.onTertiaryContainer, .tertiaryContainer),
    (.onError, .error), (.onErrorContainer, .errorContainer), (.inverseOnSurface, .inverseSurface),
    (.onSurfaceVariant, .surfaceVariant),
]

/// Faixa de tom que a biblioteca de cor evita para cor de fundo (`DynamicColor.swift`, "awkward zone").
let avoidedToneBand: Range<Double> = 50..<60

/// Claridade L* (0 a 100) e matiz em graus no CIELAB, branco D65. O "tom" do espaço de cor HCT
/// do Material é o L* do CIELAB.
func cielab(_ hex: UInt32) -> (lightness: Double, hue: Double) {
    func linear(_ shift: UInt32) -> Double {
        let channel = Double((hex >> shift) & 0xFF) / 255
        return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
    func f(_ t: Double) -> Double { t > 216.0 / 24389 ? cbrt(t) : (24389.0 / 27 * t + 16) / 116 }
    let r = linear(16), g = linear(8), b = linear(0)
    let x = (0.41233895 * r + 0.35762064 * g + 0.18051042 * b) / 0.95047
    let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    let z = (0.01932141 * r + 0.11916382 * g + 0.95034478 * b) / 1.08883
    let hue = atan2(200 * (f(y) - f(z)), 500 * (f(x) - f(y))) * 180 / .pi
    return (116 * f(y) - 16, hue < 0 ? hue + 360 : hue)
}

/// Distância angular entre dois matizes, de 0 a 180 graus.
func hueDistance(_ a: Double, _ b: Double) -> Double {
    let d = abs(a - b).truncatingRemainder(dividingBy: 360)
    return min(d, 360 - d)
}

@Suite struct ColorSchemeGeneratedTests {
    @Test func eightSchemesAreDistinct() { #expect(Set(allSchemeCases.map(\.scheme)).count == 8) }

    @Test(arguments: allSchemeCases) func resolvePicksMatchingScheme(c: SchemeCase) {
        #expect(MDColorScheme.resolve(theme: c.theme, dark: c.dark, highContrast: c.highContrast) == c.scheme)
    }
    @Test(arguments: allSchemeCases) func scrimAndShadowAreBlack(c: SchemeCase) {
        #expect(c.scheme.scrim == 0x000000 && c.scheme.shadow == 0x000000)
    }
    /// Na variante fidelity, o contêiner primário do contraste padrão tem o matiz da semente e o tom
    /// (L*) dela, salvo quando esse tom cai entre 50 e 59: a biblioteca evita essa faixa em cor de
    /// fundo e leva o tom a 49 no claro e a 60 no escuro.
    @Test(arguments: allSchemeCases.filter { !$0.highContrast })
    func fidelityKeepsSeedFamilyInPrimaryContainer(c: SchemeCase) {
        let seed = cielab(c.theme.seed)
        let container = cielab(c.scheme.primaryContainer)
        let expectedTone = avoidedToneBand.contains(seed.lightness) ? (c.dark ? 60 : 49) : seed.lightness
        #expect(abs(container.lightness - expectedTone) < 0.5, "\(c.name): L* \(container.lightness), esperado \(expectedTone)")
        #expect(hueDistance(container.hue, seed.hue) < 2, "\(c.name): matiz \(container.hue), semente \(seed.hue)")
    }
    @Test func seedTonesExplainThePrimaryContainers() {
        #expect(!avoidedToneBand.contains(cielab(MDTheme.blue.seed).lightness))
        #expect(avoidedToneBand.contains(cielab(MDTheme.pink.seed).lightness))
        #expect(MDColorScheme.blueLight.primaryContainer == MDTheme.blue.seed)
        #expect(MDColorScheme.blueDark.primaryContainer == MDTheme.blue.seed)
    }
    @Test(arguments: allSchemeCases) func textOnSurfacesMeetsMinimum(c: SchemeCase) {
        let minimum = c.highContrast ? MDContrast.textMinimumHighContrast : MDContrast.textMinimum
        for (text, surface) in textOnSurfacePairs {
            let r = MDContrast.ratio(c.scheme[text], c.scheme[surface])
            #expect(r >= minimum, "\(c.name): \(text) sobre \(surface) = \(r)")
        }
    }
    @Test(arguments: allSchemeCases) func onColorsOnTheirContainersMeetMinimum(c: SchemeCase) {
        let minimum = c.highContrast ? MDContrast.textMinimumHighContrast : MDContrast.textMinimum
        for (text, surface) in onColorPairs {
            let r = MDContrast.ratio(c.scheme[text], c.scheme[surface])
            #expect(r >= minimum, "\(c.name): \(text) sobre \(surface) = \(r)")
        }
    }
    @Test(arguments: allSchemeCases) func controlOutlineMeetsMinimum(c: SchemeCase) {
        for surface in usedSurfaces {
            let r = MDContrast.ratio(c.scheme.outline, c.scheme[surface])
            #expect(r >= MDContrast.controlOutlineMinimum, "\(c.name): outline sobre \(surface) = \(r)")
        }
    }
}
