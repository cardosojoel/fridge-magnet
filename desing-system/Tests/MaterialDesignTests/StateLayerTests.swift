import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct StateLayerTests {
    @Test func systemOpacitiesMatch34021() {
        #expect(MDStateLayer.hoverOpacity == 0.08 && MDStateLayer.focusOpacity == 0.10)
        #expect(MDStateLayer.pressedOpacity == 0.10 && MDStateLayer.draggedOpacity == 0.16)
    }
    static let precedence: [(state: MDInteractionState, opacity: Double)] = [
        (MDInteractionState(), 0), (MDInteractionState(isHovered: true), 0.08),
        (MDInteractionState(isFocused: true), 0.10), (MDInteractionState(isPressed: true), 0.10),
        (MDInteractionState(isHovered: true, isPressed: true), 0.10), (MDInteractionState(isHovered: true, isFocused: true), 0.10),
        (MDInteractionState(isPressed: true, isDragged: true), 0.16),
        (MDInteractionState(isEnabled: false, isPressed: true), 0), (MDInteractionState(isEnabled: false, isHovered: true), 0),
    ]
    @Test(arguments: precedence) func opacityFollowsPrecedence(row: (state: MDInteractionState, opacity: Double)) {
        #expect(MDStateLayer.opacity(for: row.state) == row.opacity)
    }
    @Test func disabledOpacitiesPerComponent() {
        #expect(MDDisabledOpacity.content == 0.38 && MDDisabledOpacity.buttonContainer == 0.10 && MDDisabledOpacity.outline == 0.12)
        #expect(MDDisabledOpacity.filledFieldContainer == 0.04 && MDDisabledOpacity.cardContainer == 0.38)
        #expect(MDDisabledOpacity.chipContainer == 0.12)
    }
    @Test func disabledColorsUseOnSurface() {   // Review Focus 5
        let d = MDComponentColors(container: .md(.primary), content: .md(.onPrimary), outline: .md(.outline),
                                  stateLayer: .onPrimary, elevation: .level1, hoveredElevation: .level2).disabled()
        #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.10))
        #expect(d.content == MDRoleStyle(.onSurface, opacity: 0.38))
        #expect(d.outline == MDRoleStyle(.onSurface, opacity: 0.12))
        #expect(d.elevation == .level0 && d.hoveredElevation == nil)
    }
    @Test func disabledKeepsAbsentPartsAbsent() {
        let d = MDComponentColors(container: nil, content: .md(.primary), outline: nil, stateLayer: .primary, elevation: .level0).disabled()
        #expect(d.container == nil && d.outline == nil)
    }
    @Test func disabledAcceptsComponentContainerOpacity() {   // chips: onSurface a 0,12
        let d = MDComponentColors(container: .md(.secondaryContainer), content: .md(.onSecondaryContainer), outline: nil, stateLayer: .onSecondaryContainer, elevation: .level0)
            .disabled(containerOpacity: MDDisabledOpacity.chipContainer)
        #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.12))
    }
    @Test func disabledElevatedCardKeepsSurfaceAndLevel1() {   // _md-comp-elevated-card.scss L25, L41, L43
        let d = MDComponentColors(container: .md(.surfaceContainerLow), content: .md(.onSurface), outline: nil, stateLayer: .onSurface,
                                  elevation: .level1, hoveredElevation: .level2)
            .disabled(containerOpacity: MDDisabledOpacity.cardContainer, containerRole: .surface, elevation: .level1)
        #expect(d.container == MDRoleStyle(.surface, opacity: 0.38))
        #expect(d.elevation == .level1 && d.hoveredElevation == nil)
        #expect(d.content == MDRoleStyle(.onSurface, opacity: 0.38))
    }
    @Test func disabledFilledCardUsesSurfaceVariantAtLevel0() {   // _md-comp-filled-card.scss L25, L41, L43
        let d = MDComponentColors(container: .md(.surfaceContainerHighest), content: .md(.onSurface), outline: nil, stateLayer: .onSurface,
                                  elevation: .level0, hoveredElevation: .level1)
            .disabled(containerOpacity: MDDisabledOpacity.cardContainer, containerRole: .surfaceVariant)
        #expect(d.container == MDRoleStyle(.surfaceVariant, opacity: 0.38))
        #expect(d.elevation == .level0)
    }
    @Test func disabledDefaultsStayOnSurfaceAtLevel0() {
        let d = MDComponentColors(container: .md(.primary), content: .md(.onPrimary), outline: nil, stateLayer: .onPrimary, elevation: .level3).disabled()
        #expect(d.container?.role == .onSurface && d.elevation == .level0)
    }
    @Test func hoverRaisesElevationOnlyWhenDefined() {
        let fab = MDComponentColors(container: .md(.primaryContainer), content: .md(.onPrimaryContainer), outline: nil, stateLayer: .onPrimaryContainer, elevation: .level3, hoveredElevation: .level4)
        #expect(fab.elevation(isHovered: true) == .level4 && fab.elevation(isHovered: false) == .level3)
        let flat = MDComponentColors(container: nil, content: .md(.primary), outline: nil, stateLayer: .primary, elevation: .level0)
        #expect(flat.elevation(isHovered: true) == .level0)
    }
    @MainActor @Test func surfaceBuilds() {
        _ = MDInteractiveSurface(colors: .init(container: .md(.primary), content: .md(.onPrimary), outline: nil, stateLayer: .onPrimary, elevation: .level0),
                                 shape: MDRoundedShape(.full), isPressed: false) { Text(verbatim: "x") }
    }
}
