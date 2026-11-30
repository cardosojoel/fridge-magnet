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
        // APIClient de teste, com coordenador próprio: `APIClient()` registraria o aviso de
        // sessão encerrada no coordenador do app hospedeiro.
        let apiClient = APIClient(transport: PushTestTransport(), baseURL: URL(string: "http://test.local")!)
        _ = NotificationPrimerView(pushRegistrationService: PushRegistrationService(apiClient: apiClient))
    }
}
