import Testing
import SwiftUI
@testable import MaterialDesign

enum NavTab: Hashable, Sendable { case mural, casa }

@Suite struct NavigationTests {
    @Test func barOrRailRule() {
        #expect(MDNavigationLayout.variant(horizontalSizeClass: .compact, platform: .iOS) == .bar)
        #expect(MDNavigationLayout.variant(horizontalSizeClass: nil, platform: .iOS) == .bar)
        #expect(MDNavigationLayout.variant(horizontalSizeClass: .regular, platform: .iOS) == .rail)
        #expect(MDNavigationLayout.variant(horizontalSizeClass: .compact, platform: .macOS) == .rail)
        #expect(MDNavigationLayout.variant(horizontalSizeClass: nil, platform: .macOS) == .rail)
    }
    @Test func railBackgroundCoversTheSideSafeAreaToo() {
        let edges = MDNavigationRailMetrics.backgroundSafeAreaEdges
        #expect(edges.contains(.top) && edges.contains(.bottom) && edges.contains(.leading) && !edges.contains(.trailing))
    }
    @Test func shortcutKeys() {
        #expect(MDNavigationLayout.shortcutKey(forIndex: 0) == "1" && MDNavigationLayout.shortcutKey(forIndex: 1) == "2")
        #expect(MDNavigationLayout.shortcutKey(forIndex: 8) == "9")
        #expect(MDNavigationLayout.shortcutKey(forIndex: 9) == nil && MDNavigationLayout.shortcutKey(forIndex: -1) == nil)
    }
    @Test func visibleDestinationFallsBackToFirst() {   // Review Focus 3
        #expect(MDNavigationLayout.visibleID(selection: NavTab.casa, ids: [.mural, .casa]) == .casa)
        #expect(MDNavigationLayout.visibleID(selection: NavTab.casa, ids: [.mural]) == .mural)
        #expect(MDNavigationLayout.visibleID(selection: NavTab.casa, ids: []) == nil)
    }
    @Test func hiddenDestinationsStayAliveButSilent() {
        #expect(MDNavigationLayout.visibility(isVisible: true) == MDDestinationVisibility(opacity: 1, allowsHitTesting: true, accessibilityHidden: false, controlsDisabled: false))
        #expect(MDNavigationLayout.visibility(isVisible: false) == MDDestinationVisibility(opacity: 0, allowsHitTesting: false, accessibilityHidden: true, controlsDisabled: true))
    }
    @Test func itemColors() {
        #expect(MDNavigationItemColors.resolve(isSelected: true) == MDNavigationItemColors(icon: .onSecondaryContainer, label: .secondary, indicator: .secondaryContainer))
        #expect(MDNavigationItemColors.resolve(isSelected: false) == MDNavigationItemColors(icon: .onSurfaceVariant, label: .onSurfaceVariant, indicator: nil))
        #expect(MDNavigationItemColors.stateLayer == .onSecondaryContainer)
    }
    @Test func barAndRailMetrics() {
        #expect(MDNavigationBarMetrics.height == 64 && MDNavigationBarMetrics.indicatorWidth == 56 && MDNavigationBarMetrics.indicatorHeight == 32)
        #expect(MDNavigationBarMetrics.iconSize == 24 && MDNavigationBarMetrics.indicatorLabelSpace == 4 && MDNavigationBarMetrics.itemVerticalPadding == 6)
        #expect(MDNavigationBarMetrics.container == .surfaceContainer && MDNavigationBarMetrics.label == .labelMedium)
        #expect(MDNavigationRailMetrics.width == 96 && MDNavigationRailMetrics.topSpace == 44 && MDNavigationRailMetrics.itemHeight == 64)
        #expect(MDNavigationRailMetrics.itemVerticalSpace == 4 && MDNavigationRailMetrics.indicatorWidth == 56 && MDNavigationRailMetrics.indicatorHeight == 32)
        #expect(MDNavigationRailMetrics.iconLabelSpace == 4 && MDNavigationRailMetrics.container == .surface && MDNavigationRailMetrics.label == .labelMedium)
    }
    @Test func topAppBarTokens() {
        #expect(MDTopAppBarAppearance.resolve(isScrolled: false) == MDTopAppBarAppearance(container: .surface, elevation: .level0))
        #expect(MDTopAppBarAppearance.resolve(isScrolled: true) == MDTopAppBarAppearance(container: .surfaceContainer, elevation: .level2))
        #expect(MDTopAppBarMetrics.height == 64 && MDTopAppBarMetrics.leadingSpace == 4 && MDTopAppBarMetrics.trailingSpace == 4)
        #expect(MDTopAppBarMetrics.titleInsetWithoutLeading == 16 && MDTopAppBarMetrics.title == .titleLarge)
        #expect(MDTopAppBarMetrics.titleColor == .onSurface && MDTopAppBarMetrics.leadingIconColor == .onSurface && MDTopAppBarMetrics.trailingIconColor == .onSurfaceVariant)
    }
    @MainActor @Test func navigationViewsBuild() {
        let d = [MDNavigationDestination(NavTab.mural, title: "a", systemImage: "house"), MDNavigationDestination(NavTab.casa, title: "b", systemImage: "person.2")]
        _ = MDNavigationContainer(selection: .constant(NavTab.mural), destinations: d) { tab in Text(verbatim: "\(tab)") }
        _ = MDNavigationBar(selection: .constant(NavTab.casa), destinations: d)
        _ = MDNavigationRail(selection: .constant(NavTab.casa), destinations: d)
        _ = MDTopAppBar(title: "x", isScrolled: true) { Image(systemName: "xmark") } trailing: { Image(systemName: "plus") }
        _ = MDTopAppBar(title: "x")
    }
}
