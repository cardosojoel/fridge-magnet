import XCTest
@testable import FridgeMagnet

@MainActor
final class OnboardingSignOutTests: XCTestCase {
    func testSignOutIsUnavailableWhileCreatingOrJoining() {
        XCTAssertFalse(OnboardingView.isSignOutDisabled(isCreating: false, isJoining: false))
        XCTAssertTrue(OnboardingView.isSignOutDisabled(isCreating: true, isJoining: false))
        XCTAssertTrue(OnboardingView.isSignOutDisabled(isCreating: false, isJoining: true))
        XCTAssertTrue(OnboardingView.isSignOutDisabled(isCreating: true, isJoining: true))
    }
}
