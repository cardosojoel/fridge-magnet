import Testing
import SwiftUI
@testable import MaterialDesign

func hex(_ style: MDRoleStyle, in env: EnvironmentValues) -> UInt32 {
    let c = style.resolve(in: env).resolve(in: env).cgColor.components!
    return (UInt32((c[0] * 255).rounded()) << 16) | (UInt32((c[1] * 255).rounded()) << 8) | UInt32((c[2] * 255).rounded())
}

@Suite struct ThemeEnvironmentTests {
    @Test func defaultEnvironmentIsBlueLightStandard() {
        #expect(MDColorScheme.resolve(in: EnvironmentValues()) == .blueLight)
        #expect(hex(MDRoleStyle(.primary), in: EnvironmentValues()) == MDColorScheme.blueLight.primary)
    }
    @Test(arguments: allSchemeCases) func environmentPicksSchemeForEveryRole(c: SchemeCase) {
        var env = EnvironmentValues()
        env.mdTheme = c.theme
        env.colorScheme = c.dark ? .dark : .light
        env.mdHighContrastOverride = c.highContrast
        for role in MDColorRole.allCases { #expect(hex(MDRoleStyle(role), in: env) == c.scheme[role], "\(c.name) \(role)") }
    }
    @Test func nilOverrideFallsBackToSystemContrast() {
        var env = EnvironmentValues(); env.mdTheme = .pink; env.mdHighContrastOverride = nil
        #expect(MDColorScheme.resolve(in: env) == .pinkLight)
    }
    @Test func opacityTravelsToResolvedColor() {
        let alpha = MDRoleStyle(.onSurface, opacity: 0.38).resolve(in: EnvironmentValues()).resolve(in: EnvironmentValues()).opacity
        #expect(abs(Double(alpha) - 0.38) < 0.002)
    }
    @Test func shorthandBuildsRoleStyle() {
        let s: MDRoleStyle = .md(.error, opacity: 0.5)
        #expect(s == MDRoleStyle(.error, opacity: 0.5))
    }
    @MainActor @Test func themeModifiersCompose() { _ = Text(verbatim: "x").foregroundStyle(.md(.onSurface)).mdTheme(.pink).mdBackground() }
}
