#if DEBUG
import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct CatalogTests {
    @Test func fourVariantsCoverBothThemesInLightAndDark() {
        let pairs = MDCatalogVariant.allCases.map { "\($0.theme)-\($0.colorScheme == .dark)" }
        #expect(Set(pairs) == ["blue-false", "blue-true", "pink-false", "pink-true"])
    }
    @Test func sectionsCoverTokensAndEveryComponentGroup() {
        #expect(MDCatalogSection.allCases == [.colors, .typography, .shape, .spacing, .elevation, .motion,
                                             .actions, .containers, .input, .navigation, .feedback])
    }
    @MainActor @Test func catalogBuilds() { _ = MDCatalogView() }

    /// O fundo do painel tem de seguir o ambiente do próprio painel, não o de fora: um painel escuro dentro de um
    /// app claro (e o contrário) pinta a superfície do seu tema, esquema e contraste.
    @MainActor @Test func panelBackgroundFollowsThePanelsOwnEnvironment() throws {
        let size = CGSize(width: 360, height: 160)
        for variant in MDCatalogVariant.allCases {
            for highContrast in [false, true] {
                for outer in [ColorScheme.light, .dark] {
                    var environment = EnvironmentValues()
                    environment.mdTheme = variant.theme
                    environment.colorScheme = variant.colorScheme
                    environment.mdHighContrastOverride = highContrast
                    let expected = Double((MDColorScheme.resolve(in: environment)[.surface] >> 16) & 0xFF) / 255
                    let panel = MDCatalogPanel(variant: variant, section: .spacing, highContrast: highContrast)
                        .environment(\.mdTheme, .blue)
                        .environment(\.colorScheme, outer)
                        .environment(\.mdHighContrastOverride, false)
                    // Ponto à direita do painel, longe do texto e dos cantos recortados.
                    let red = try #require(ContainersTests.redChannel(of: panel, size: size, x: 340, y: 80))
                    #expect(abs(red - expected) < 0.01, "\(variant) alto contraste \(highContrast) por fora \(outer)")
                }
            }
        }
    }
}
#endif
