import XCTest
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class FMThemePreferenceTests: XCTestCase {
    func testNoChoiceFallsBackToBlue() {   // Review Focus 1
        XCTAssertEqual(FMThemePreference.resolvedTheme(nil), .blue)
    }
    func testExplicitChoiceWins() {
        XCTAssertEqual(FMThemePreference.resolvedTheme(.pink), .pink)
        XCTAssertEqual(FMThemePreference.resolvedTheme(.blue), .blue)
    }
    func testUnreadableStoredValueFallsBackToBlue() {   // Review Focus 1
        XCTAssertEqual(FMThemePreference.resolvedTheme(MDTheme(rawValue: "verde")), .blue)
    }
    func testStorageKeyIsPinned() {
        XCTAssertEqual(FMThemePreference.storageKey, "fm.deviceTheme")
    }
    func testSegmentsOfferBlueThenPinkWithCopy() {
        XCTAssertEqual(FMThemePreference.segments.map(\.value), [.blue, .pink])
        XCTAssertEqual(FMThemePreference.segments.map(\.title), [FMCopy.deviceThemeBlue, FMCopy.deviceThemePink])
    }
    func testRowsBuild() {
        _ = DeviceThemeRow()
        #if DEBUG
        _ = DebugCatalogRow()
        #endif
    }
}
