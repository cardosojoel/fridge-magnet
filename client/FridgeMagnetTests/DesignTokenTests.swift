import XCTest
import MaterialDesign
@testable import FridgeMagnet

/// O pacote `MaterialDesign` testa os tokens do Material (espaçamento, tipografia, formas, papéis
/// de cor). Este arquivo trava só as medidas que são do app e não do pacote, para uma fase futura
/// não mudar 56pt para 52pt em silêncio.
final class DesignTokenTests: XCTestCase {
    /// Medidas do app que o Material não define: tamanhos do compose e da folha, da prévia de
    /// local, da miniatura, da linha de membro e do botão do login — travadas por teste para
    /// ninguém "arredondar" um valor depois sem passar pelo desenho.
    func testAppMetricsMatchUISpec() {
        XCTAssertEqual(FMAppMetrics.composeSheetMinWidth, 560)
        XCTAssertEqual(FMAppMetrics.composeSheetMinHeight, 640)
        XCTAssertEqual(FMAppMetrics.composePhotoInviteMinHeight, 200)
        XCTAssertEqual(FMAppMetrics.locationPreviewHeight, 120)
        XCTAssertEqual(FMAppMetrics.stagedPhotoThumbnailSize, 96)
        XCTAssertEqual(FMAppMetrics.memberRowMinHeight, 56)
        XCTAssertEqual(FMAppMetrics.loginButtonMinHeight, 48)
    }

    func testMaterialDesignPackageIsLinked() {
        XCTAssertEqual(MDSpacing.s16, 16)
        XCTAssertEqual(MDTheme.defaultTheme, .blue)
    }
}
