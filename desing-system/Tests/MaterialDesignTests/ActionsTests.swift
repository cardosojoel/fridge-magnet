import Testing
import SwiftUI
@testable import MaterialDesign

typealias ColorRow = (container: MDColorRole?, content: MDColorRole, outline: MDColorRole?, stateLayer: MDColorRole)
func matches(_ c: MDComponentColors, _ r: ColorRow) -> Bool {
    c.container == r.container.map { MDRoleStyle($0) } && c.content == MDRoleStyle(r.content)
        && c.outline == r.outline.map { MDRoleStyle($0) } && c.stateLayer == r.stateLayer
}

@Suite struct ActionsTests {
    @Test func buttonMetricsMatchButtonSmall() {
        #expect(MDButtonMetrics.containerHeight == 40 && MDButtonMetrics.leadingSpace == 16 && MDButtonMetrics.trailingSpace == 16)
        #expect(MDButtonMetrics.iconSize == 20 && MDButtonMetrics.iconLabelSpace == 8 && MDButtonMetrics.outlineWidth == 1)
        #expect(MDButtonMetrics.corner == .full && MDButtonMetrics.label == .labelLarge)
    }
    static let buttonRows: [(variant: MDButtonVariant, colors: ColorRow, elevation: MDElevation)] = [
        (.filled, (.primary, .onPrimary, nil, .onPrimary), .level0),
        (.tonal, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer), .level0),
        (.outlined, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .level0),
        (.text, (nil, .primary, nil, .primary), .level0),
        (.elevated, (.surfaceContainerLow, .primary, nil, .primary), .level1),
    ]
    @Test(arguments: buttonRows) func buttonColorsFollowTokens(row: (variant: MDButtonVariant, colors: ColorRow, elevation: MDElevation)) {
        #expect(matches(row.variant.colors, row.colors) && row.variant.colors.elevation == row.elevation)
    }
    @Test(arguments: MDButtonVariant.allCases) func disabledButtonLooksDisabled(variant: MDButtonVariant) {   // Review Focus 5
        let d = variant.colors.disabled()
        #expect(d.content == MDRoleStyle(.onSurface, opacity: 0.38) && d.elevation == .level0)
        if variant.colors.container != nil { #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.10)) }
    }
    @Test func iconButtonMetrics() {
        #expect(MDIconButtonMetrics.containerSize == 40 && MDIconButtonMetrics.iconSize == 24 && MDIconButtonMetrics.corner == .full)
    }
    static let iconRows: [(variant: MDIconButtonVariant, selected: Bool?, colors: ColorRow)] = [
        (.standard, nil, (nil, .onSurfaceVariant, nil, .onSurfaceVariant)), (.standard, false, (nil, .onSurfaceVariant, nil, .onSurfaceVariant)),
        (.standard, true, (nil, .primary, nil, .primary)),
        (.filled, nil, (.primary, .onPrimary, nil, .onPrimary)), (.filled, true, (.primary, .onPrimary, nil, .onPrimary)),
        (.filled, false, (.surfaceContainer, .onSurfaceVariant, nil, .onSurfaceVariant)),
        (.tonal, nil, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer)),
        (.tonal, false, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer)),
        (.tonal, true, (.secondary, .onSecondary, nil, .onSecondary)),
        (.outlined, nil, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant)), (.outlined, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant)),
        (.outlined, true, (.inverseSurface, .inverseOnSurface, nil, .inverseOnSurface)),
    ]
    @Test(arguments: iconRows) func iconButtonColorsFollowTokens(row: (variant: MDIconButtonVariant, selected: Bool?, colors: ColorRow)) {
        let c = row.variant.colors(isSelected: row.selected)
        #expect(matches(c, row.colors) && c.elevation == .level0)
    }
    @Test func outlinedToggleSignalsSelectionByShape() {   // Review Focus 1
        let off = MDIconButtonVariant.outlined.colors(isSelected: false), on = MDIconButtonVariant.outlined.colors(isSelected: true)
        #expect(off.outline != nil && off.container == nil)
        #expect(on.outline == nil && on.container != nil)
    }
    @Test func iconButtonStyleAnnouncesSelectionOnlyWhenOn() {   // vale para o estilo público, não só para MDIconButton
        #expect(MDIconButtonStyle.selectionTraits(isSelected: true) == .isSelected)
        #expect(MDIconButtonStyle.selectionTraits(isSelected: false) == [])
        #expect(MDIconButtonStyle.selectionTraits(isSelected: nil) == [])
    }
    @Test func fabMetricsAndColors() {
        #expect(MDFABMetrics.size == 56 && MDFABMetrics.iconSize == 24 && MDFABMetrics.corner == .large)
        #expect(MDFABMetrics.extendedHeight == 56 && MDFABMetrics.extendedLeadingSpace == 16 && MDFABMetrics.extendedTrailingSpace == 20)
        #expect(MDFABMetrics.extendedIconLabelSpace == 12 && MDFABMetrics.screenMargin == 16 && MDFABMetrics.extendedLabel == .labelLarge)
        #expect(MDFABColors.standard == MDComponentColors(container: .md(.primaryContainer), content: .md(.onPrimaryContainer), outline: nil,
                                                          stateLayer: .onPrimaryContainer, elevation: .level3, hoveredElevation: .level4))
    }
    @MainActor @Test func actionViewsBuild() {
        _ = Button(action: {}) { MDButtonLabel(title: "x", systemImage: "plus") }.buttonStyle(.md(.filled, fullWidth: true))
        _ = MDIconButton(systemImage: "heart", accessibilityLabel: "x", variant: .outlined, isSelected: true) {}
        _ = MDIconButton(accessibilityLabel: "x", variant: .outlined, isSelected: false, action: {}) { Text(verbatim: "👍") }
        _ = Text(verbatim: "x").mdFloatingActionButton { MDFAB(systemImage: "plus", accessibilityLabel: "x") {} }
        _ = MDExtendedFAB(title: "x", systemImage: "plus") {}
    }
}
