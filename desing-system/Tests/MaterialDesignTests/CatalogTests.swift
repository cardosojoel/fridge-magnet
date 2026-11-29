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
}
#endif
