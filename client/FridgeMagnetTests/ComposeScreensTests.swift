import XCTest
@testable import FridgeMagnet

@MainActor
final class ComposeScreensTests: XCTestCase {
    func testEveryUploadStateHasItsOverlay() {
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .pending), .progress)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .uploading), .progress)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .failed), .failed)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .uploaded(objectKey: "k")), .none)
    }

    func testComposeBuildsInBothModes() {
        _ = ComposeRecadoView(mode: .new) { _ in }
        _ = ComposeRecadoView(mode: .editing(recadoID: UUID()), initialText: "x") { _ in }
    }
}
