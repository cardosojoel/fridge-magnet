#if DEBUG
import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct CatalogTests {
    @Test func fourVariantsCoverBothThemesInLightAndDark() {
        let pairs = MDCatalogVariant.allCases.map { "\($0.theme)-\($0.colorScheme == .dark)" }
        #expect(Set(pairs) == ["blue-false", "blue-true", "pink-false", "pink-true"])
    }
    @Test func sectionsCoverTokensAndEveryComponentGroup() {
        #expect(MDCatalogSection.allCases == [.colors, .typography, .shape, .spacing, .elevation, .motion,
                                             .actions, .containers, .input, .navigation, .feedback])
    }
    @MainActor @Test func catalogBuilds() { _ = MDCatalogView() }

    /// O fundo do painel tem de seguir o ambiente do próprio painel, não o de fora: um painel escuro dentro de um
    /// app claro (e o contrário) pinta a superfície do seu tema, esquema e contraste.
    @MainActor @Test func panelBackgroundFollowsThePanelsOwnEnvironment() throws {
        let size = CGSize(width: 360, height: 160)
        for variant in MDCatalogVariant.allCases {
            for highContrast in [false, true] {
                for outer in [ColorScheme.light, .dark] {
                    var environment = EnvironmentValues()
                    environment.mdTheme = variant.theme
                    environment.colorScheme = variant.colorScheme
                    environment.mdHighContrastOverride = highContrast
                    let expected = Double((MDColorScheme.resolve(in: environment)[.surface] >> 16) & 0xFF) / 255
                    let panel = MDCatalogPanel(variant: variant, section: .spacing, highContrast: highContrast)
                        .environment(\.mdTheme, .blue)
                        .environment(\.colorScheme, outer)
                        .environment(\.mdHighContrastOverride, false)
                    // Ponto à direita do painel, longe do texto e dos cantos recortados.
                    let red = try #require(ContainersTests.redChannel(of: panel, size: size, x: 340, y: 80))
                    #expect(abs(red - expected) < 0.01, "\(variant) alto contraste \(highContrast) por fora \(outer)")
                }
            }
        }
    }

    /// Bytes RGBA da vista renderizada (escala 1), para comparar duas renderizações.
    @MainActor static func pixels<V: View>(of view: V) -> [UInt8]? {
        let renderer = ImageRenderer(content: view.frame(width: 360).background(Color.white))
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drew = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                                          bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return drew ? data : nil
    }

    /// O fundo `surface` é igual com e sem alto contraste, então o teste do fundo não pega um contraste ignorado. Aqui
    /// a seção de cores (que tem papéis que mudam, como `surfaceDim`) tem de mudar quando o contraste muda. O
    /// `colorSchemeContrast` do sistema é só de leitura, então "nil segue o sistema" confere com o sistema padrão.
    @MainActor @Test func panelContrastFollowsTheToggle() throws {
        // A primeira renderização do processo sai com antialiasing um pouco diferente (fontes ainda frias); aquece antes.
        var previous: [UInt8]?
        for _ in 0..<10 {
            let current = Self.pixels(of: MDCatalogPanel(variant: .blueLight, section: .colors, highContrast: false))
            if current == previous { break }
            previous = current
        }
        for variant in MDCatalogVariant.allCases {
            func panel(_ highContrast: Bool?) -> some View {
                MDCatalogPanel(variant: variant, section: .colors, highContrast: highContrast)
            }
            let off = try #require(Self.pixels(of: panel(false)))
            let forced = try #require(Self.pixels(of: panel(true)))
            let followsSystem = try #require(Self.pixels(of: panel(nil)))

            #expect(off != forced, "\(variant): o alto contraste forçado não muda nada")
            #expect(followsSystem == off, "\(variant): nil com o sistema padrão tem de valer o contraste normal")
        }
    }
}
#endif
