import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct ContainersTests {
    static let cardRows: [(variant: MDCardVariant, container: MDColorRole, elevation: MDElevation, outline: MDColorRole?)] = [
        (.elevated, .surfaceContainerLow, .level1, nil), (.filled, .surfaceContainerHighest, .level0, nil), (.outlined, .surface, .level0, .outlineVariant),
    ]
    @Test(arguments: cardRows) func cardVariantFollowsTokens(row: (variant: MDCardVariant, container: MDColorRole, elevation: MDElevation, outline: MDColorRole?)) {
        #expect(row.variant.container == row.container && row.variant.elevation == row.elevation && row.variant.outline == row.outline)
    }
    @Test func cardMetrics() {
        #expect(MDCardMetrics.corner == .medium && MDCardMetrics.padding == 16 && MDCardMetrics.outlineWidth == 1 && MDCardMetrics.spacingBetweenCards == 8)
    }
    static let lineRows: [(overline: Bool, supporting: Bool, limit: Int, lines: MDListItemLines)] = [
        (false, false, 1, .one), (false, true, 1, .two), (false, true, 2, .three), (true, true, 1, .three),
        (true, false, 1, .two), (true, true, 2, .three), (false, true, 0, .two),
    ]
    @Test(arguments: lineRows) func listItemLines(row: (overline: Bool, supporting: Bool, limit: Int, lines: MDListItemLines)) {
        #expect(MDListItemLines.resolve(hasOverline: row.overline, hasSupporting: row.supporting, supportingLineLimit: row.limit) == row.lines)
    }
    @Test func listItemMinHeights() {
        #expect(MDListItemLines.one.minHeight == 56 && MDListItemLines.two.minHeight == 72 && MDListItemLines.three.minHeight == 88)
    }
    @Test func listItemMetricsAndColors() {
        #expect(MDListItemMetrics.leadingSpace == 16 && MDListItemMetrics.trailingSpace == 16 && MDListItemMetrics.verticalSpace == 10)
        #expect(MDListItemMetrics.betweenSpace == 12 && MDListItemMetrics.leadingIconSize == 24 && MDListItemMetrics.leadingAvatarSize == 40)
        #expect(MDListItemMetrics.headline == .bodyLarge && MDListItemMetrics.supporting == .bodyMedium && MDListItemMetrics.overline == .labelSmall)
        #expect(MDListItemColors.resolve(isSelected: false) == MDListItemColors(container: nil, headline: .onSurface, supporting: .onSurfaceVariant, overline: .onSurfaceVariant, leadingIcon: .onSurfaceVariant))
        #expect(MDListItemColors.resolve(isSelected: true) == MDListItemColors(container: .secondaryContainer, headline: .onSecondaryContainer, supporting: .onSecondaryContainer, overline: .onSecondaryContainer, leadingIcon: .onSecondaryContainer))
    }
    @Test func dividerAndSheetTokens() {
        #expect(MDDividerMetrics.thickness == 1 && MDDividerMetrics.color == .outlineVariant && MDDividerMetrics.listInset == 16)
        #expect(MDSheetMetrics.container == .surfaceContainerLow && MDSheetMetrics.corner == .extraLarge)
        #expect(MDSheetMetrics.headerTitle == .titleLarge && MDSheetMetrics.headerPadding == 24)
        #expect(MDScrimMetrics.color == .scrim && MDScrimMetrics.opacity == 0.32)
    }
    @MainActor @Test func containerViewsBuild() {
        _ = MDCard(.outlined) { Text(verbatim: "x") }
        _ = MDCard(.filled, padding: 0) { Text(verbatim: "x") }
        _ = MDListItem(headline: "x", supporting: "y", isSelected: true)
        _ = MDListItem(headline: "x") { Image(systemName: "person") }
        _ = MDDivider(leadingInset: MDDividerMetrics.listInset)
        _ = MDSheetHeader(title: "x").mdSheetStyle()
    }
}
