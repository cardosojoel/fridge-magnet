import XCTest
import MaterialDesign
@testable import FridgeMagnet

@MainActor
final class FMProgressRolesTests: XCTestCase {
    private let allSchemes: [MDColorScheme] = [MDTheme.blue, MDTheme.pink].flatMap { theme in
        [false, true].flatMap { dark in
            [false, true].map { MDColorScheme.resolve(theme: theme, dark: dark, highContrast: $0) }
        }
    }

    /// Elemento gráfico precisa de 3:1 contra o fundo (WCAG 1.4.11).
    private func assertContrast(_ indicator: MDColorRole, on background: MDColorRole, _ label: String) {
        for scheme in allSchemes {
            XCTAssertGreaterThanOrEqual(
                MDContrast.ratio(scheme[indicator], scheme[background]), MDContrast.controlOutlineMinimum, label)
        }
    }

    func testPhotoDiscIndicatorContrastsWithDiscInEveryScheme() {
        assertContrast(FMProgressRoles.onPhotoDisc.indicator, on: FMProgressRoles.onPhotoDisc.background, "disco sobre foto")
    }

    /// O botão `.outlined` não tem contêiner, então o arco de espera fica sobre a superfície da
    /// raiz. Ali o `primary` do estilo da raiz contrasta em todo esquema, e o `onPrimary` (o papel
    /// de um botão de cor cheia) não contrasta em nenhum: usá-lo nos botões contornados apaga o
    /// círculo.
    func testOutlinedButtonWaitUsesRootPrimaryNotOnPrimary() {
        XCTAssertNil(MDButtonVariant.outlined.colors.container)
        assertContrast(MDCircularProgressMetrics.indicator, on: .surface, "padrão da raiz sobre a superfície")
        let onPrimaryContrasts = allSchemes.filter {
            MDContrast.ratio($0[.onPrimary], $0[.surface]) >= MDContrast.controlOutlineMinimum
        }
        XCTAssertTrue(onPrimaryContrasts.isEmpty, "onPrimary sobre a superfície não pode ser o arco do contornado")
    }

    /// Prova da regressão: o padrão da raiz (`primary`) não contrasta com o disco inverso
    /// em algum esquema, que é o motivo de cada lugar escolher o seu papel.
    func testRootDefaultRoleWouldNotContrastWithPhotoDisc() {
        let failing = allSchemes.filter {
            MDContrast.ratio($0[MDCircularProgressMetrics.indicator], $0[FMProgressRoles.onPhotoDisc.background]) < MDContrast.controlOutlineMinimum
        }
        XCTAssertFalse(failing.isEmpty)
    }
}
