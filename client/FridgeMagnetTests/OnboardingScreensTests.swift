import XCTest
@testable import FridgeMagnet

@MainActor
final class OnboardingScreensTests: XCTestCase {
    func testCodeFieldShakesOnlyForInvalidCodeAndNeverWithReduceMotion() {
        XCTAssertTrue(JoinByCodeView.shouldShake(after: .invalidOrExpired, reduceMotion: false))
        XCTAssertFalse(JoinByCodeView.shouldShake(after: .invalidOrExpired, reduceMotion: true))
        XCTAssertFalse(JoinByCodeView.shouldShake(after: .householdFull, reduceMotion: false))
        XCTAssertFalse(JoinByCodeView.shouldShake(after: .generic, reduceMotion: false))
        XCTAssertFalse(JoinByCodeView.shouldShake(after: nil, reduceMotion: false))
    }
    func testCodeFieldShowsErrorOnlyForInvalidCode() {
        XCTAssertEqual(JoinByCodeView.fieldErrorText(for: .invalidOrExpired, message: "m"), "m")
        XCTAssertNil(JoinByCodeView.fieldErrorText(for: .householdFull, message: "m"))
        XCTAssertNil(JoinByCodeView.fieldErrorText(for: .generic, message: "m"))
        XCTAssertNil(JoinByCodeView.fieldErrorText(for: nil, message: nil))
    }
    func testScreensBuild() {
        _ = LoginView()
        _ = OnboardingView()
        _ = JoinByCodeView(viewModel: JoinByCodeViewModel())
    }
}
