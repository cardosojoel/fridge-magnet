import XCTest
import MaterialDesign
import SwiftUI
@testable import FridgeMagnet

@MainActor
final class ComposeScreensTests: XCTestCase {
    func testEveryUploadStateHasItsOverlay() {
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .pending), .progress)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .uploading), .progress)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .failed), .failed)
        XCTAssertEqual(ComposeRecadoView.stagedPhotoOverlay(for: .uploaded(objectKey: "k")), .none)
    }

    /// O rótulo do "tentar de novo" da foto é o único caminho para recuperar um envio que falhou:
    /// ele precisa ter a área tocável mínima do pacote, que a legenda sozinha (cerca de 28 de
    /// altura) não tem.
    func testRetryLabelMeetsMinimumTouchTarget() throws {
        func renderedSize<V: View>(_ view: V) throws -> CGSize {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage)
            return CGSize(width: image.width, height: image.height)
        }
        let plain = try renderedSize(
            FMOnPhotoLabel(FMCopy.muralComposePhotoUploadFailedLabel, systemImage: "arrow.clockwise.circle.fill"))
        let retry = try renderedSize(
            FMOnPhotoButtonLabel(FMCopy.muralComposePhotoUploadFailedLabel, systemImage: "arrow.clockwise.circle.fill"))
        XCTAssertLessThan(plain.height, MDTouchTarget.minimum, "a legenda sozinha é pequena demais para o dedo")
        XCTAssertGreaterThanOrEqual(retry.height, MDTouchTarget.minimum)
        XCTAssertGreaterThanOrEqual(retry.width, MDTouchTarget.minimum)
    }

    func testReminderFieldUsesDimmedRolesWhenDisabled() {
        let on = FMReminderField.roles(isEnabled: true)
        XCTAssertEqual(on.icon, MDRoleStyle(.primary))
        XCTAssertEqual(on.text, MDRoleStyle(.onSurface))
        XCTAssertEqual(on.container, MDRoleStyle(.surfaceContainerHighest))

        let off = FMReminderField.roles(isEnabled: false)
        XCTAssertEqual(off.icon, MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.content))
        XCTAssertEqual(off.text, MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.content))
        XCTAssertEqual(off.container, MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.filledFieldContainer))
    }

    func testComposeBuildsInBothModes() {
        _ = ComposeRecadoView(mode: .new) { _ in }
        _ = ComposeRecadoView(mode: .editing(recadoID: UUID()), initialText: "x") { _ in }
    }
}
