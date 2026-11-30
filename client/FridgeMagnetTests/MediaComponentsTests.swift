import XCTest
import MaterialDesign
import SwiftUI
@testable import FridgeMagnet

@MainActor
final class MediaComponentsTests: XCTestCase {
    private struct Page: Identifiable { let id: Int }

    func testPageIndicatorOnlyWithTwoOrMorePhotos() {
        XCTAssertFalse(FMPhotoCarouselRules.showsPageIndicator(itemCount: 0))
        XCTAssertFalse(FMPhotoCarouselRules.showsPageIndicator(itemCount: 1))
        XCTAssertTrue(FMPhotoCarouselRules.showsPageIndicator(itemCount: 2))
        XCTAssertTrue(FMPhotoCarouselRules.showsPageIndicator(itemCount: 10))
        XCTAssertEqual(FMPhotoCarouselRules.dotDiameter, 6)
    }
    func testLocationPreviewKeepsAppHeight() {
        XCTAssertEqual(FMLocationPreview.height, 120)
        XCTAssertEqual(FMLocationPreview.corner, .medium)
    }
    func testSkeletonKeepsOldCardFootprint() {
        XCTAssertEqual(FMSkeleton.feedCardHeight, 88)
        XCTAssertEqual(FMSkeleton.rowCount, 3)
    }
    func testComponentsBuild() {
        _ = FMPhotoCarousel(items: [Page(id: 1), Page(id: 2)]) { page in Text(verbatim: "\(page.id)") }
        _ = FMLocationPreview(lat: -23.5, lng: -46.6)
        _ = FMLocationField(text: "x", onTextChange: { _ in }, onClear: {})
        _ = FMReminderField(summary: "x", onTapSummary: {}, onClear: {})
        _ = FMSkeletonCard(height: FMSkeleton.feedCardHeight)
        _ = FMPhotoPlaceholder()
    }
}
