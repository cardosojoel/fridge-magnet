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

    /// O fundo real dos botões Google e Microsoft é `Color.accentColor`, que não segue o tema: no
    /// iOS é o azul do sistema (#007AFF no claro, #0A84FF no escuro). No Mac é a cor escolhida nos
    /// Ajustes, que o teste não enxerga (limitação registrada em `FMProgressRoles`).
    func testAccentButtonIndicatorContrastsWithSystemBlueOnIOS() {
        let systemBlue: [(dark: Bool, hex: UInt32)] = [(false, 0x007AFF), (true, 0x0A84FF)]
        for theme in [MDTheme.blue, MDTheme.pink] {
            for (dark, hex) in systemBlue {
                let scheme = MDColorScheme.resolve(theme: theme, dark: dark, highContrast: false)
                XCTAssertGreaterThanOrEqual(
                    MDContrast.ratio(scheme[FMProgressRoles.onAccentButton], hex), MDContrast.controlOutlineMinimum,
                    "botão de cor cheia, escuro: \(dark)")
            }
        }
    }

    func testAppleButtonIndicatorContrastsWithBlackAndWhiteButton() {
        // Botão da Apple: preto no esquema claro, branco no escuro.
        for theme in [MDTheme.blue, MDTheme.pink] {
            let light = MDColorScheme.resolve(theme: theme, dark: false, highContrast: false)
            let dark = MDColorScheme.resolve(theme: theme, dark: true, highContrast: false)
            XCTAssertGreaterThanOrEqual(MDContrast.ratio(light[FMProgressRoles.onAppleButton], 0x000000), MDContrast.controlOutlineMinimum)
            XCTAssertGreaterThanOrEqual(MDContrast.ratio(dark[FMProgressRoles.onAppleButton], 0xFFFFFF), MDContrast.controlOutlineMinimum)
        }
    }

    /// Premissa da Task 6: o botão `.outlined` não tem contêiner, então o arco de espera fica
    /// sobre a superfície da raiz. Ali o `primary` do estilo da raiz contrasta em todo esquema, e o
    /// `onPrimary` (o papel dos botões de cor cheia de hoje) não contrasta em nenhum: esquecer o
    /// papel antigo nos botões contornados apaga o círculo.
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
