import XCTest
@testable import FridgeMagnet

@MainActor
final class HouseholdScreensTests: XCTestCase {
    func testCasaTopBarUsesTabLabel() {
        XCTAssertEqual(HouseholdView.topBarTitle, FMCopy.householdTabLabel)
    }
    func testScreensBuild() {
        _ = HouseholdView()
        _ = InviteSheet()
        _ = NotificationPrimerView(pushRegistrationService: PushRegistrationService(apiClient: APIClient()))
    }
}
