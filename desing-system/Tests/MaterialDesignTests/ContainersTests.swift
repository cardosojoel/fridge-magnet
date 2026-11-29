import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct ContainersTests {
    static let cardRows: [(variant: MDCardVariant, container: MDColorRole, elevation: MDElevation, outline: MDColorRole?)] = [
        (.elevated, .surfaceContainerLow, .level1, nil), (.filled, .surfaceContainerHighest, .level0, nil), (.outlined, .surface, .level0, .outlineVariant),
    ]
    @Test(arguments: cardRows) func cardVariantFollowsTokens(row: (variant: MDCardVariant, container: MDColorRole, elevation: MDElevation, outline: MDColorRole?)) {
        #expect(row.variant.container == row.container && row.variant.elevation == row.elevation && row.variant.outline == row.outline)
    }
    @Test func cardMetrics() {
        #expect(MDCardMetrics.corner == .medium && MDCardMetrics.padding == 16 && MDCardMetrics.outlineWidth == 1 && MDCardMetrics.spacingBetweenCards == 8)
    }
    static let lineRows: [(overline: Bool, supporting: Bool, limit: Int, lines: MDListItemLines)] = [
        (false, false, 1, .one), (false, true, 1, .two), (false, true, 2, .three), (true, true, 1, .three),
        (true, false, 1, .two), (true, true, 2, .three), (false, true, 0, .two),
    ]
    @Test(arguments: lineRows) func listItemLines(row: (overline: Bool, supporting: Bool, limit: Int, lines: MDListItemLines)) {
        #expect(MDListItemLines.resolve(hasOverline: row.overline, hasSupporting: row.supporting, supportingLineLimit: row.limit) == row.lines)
    }
    @Test func listItemTitleWrapsOnlyAtAccessibilitySizes() {
        #expect(MDListItemLines.headlineLineLimit(for: .large) == 1 && MDListItemLines.headlineLineLimit(for: .xxxLarge) == 1)
        #expect(MDListItemLines.headlineLineLimit(for: .accessibility1) == nil && MDListItemLines.headlineLineLimit(for: .accessibility5) == nil)
    }
    #if canImport(AppKit)
    @MainActor @Test func listItemGrowsPastItsMinimumWhenTheTitleWraps() {
        let title = "Um título bem comprido que precisa quebrar em várias linhas"
        func height(_ size: DynamicTypeSize) -> CGFloat {
            NSHostingController(rootView: MDListItem(headline: title).environment(\.dynamicTypeSize, size).frame(width: 200))
                .sizeThatFits(in: CGSize(width: 200, height: 2000)).height
        }
        #expect(height(.large) == MDListItemLines.one.minHeight)
        #expect(height(.accessibility3) > MDListItemLines.one.minHeight)
    }
    #endif
    @Test func listItemMinHeights() {
        #expect(MDListItemLines.one.minHeight == 56 && MDListItemLines.two.minHeight == 72 && MDListItemLines.three.minHeight == 88)
    }
    @Test func listItemMetricsAndColors() {
        #expect(MDListItemMetrics.leadingSpace == 16 && MDListItemMetrics.trailingSpace == 16 && MDListItemMetrics.verticalSpace == 10)
        #expect(MDListItemMetrics.betweenSpace == 12 && MDListItemMetrics.leadingIconSize == 24 && MDListItemMetrics.leadingAvatarSize == 40)
        #expect(MDListItemMetrics.headline == .bodyLarge && MDListItemMetrics.supporting == .bodyMedium && MDListItemMetrics.overline == .labelSmall)
        #expect(MDListItemColors.resolve(isSelected: false) == MDListItemColors(container: nil, headline: .onSurface, supporting: .onSurfaceVariant, overline: .onSurfaceVariant, leadingIcon: .onSurfaceVariant))
        #expect(MDListItemColors.resolve(isSelected: true) == MDListItemColors(container: .secondaryContainer, headline: .onSecondaryContainer, supporting: .onSecondaryContainer, overline: .onSecondaryContainer, leadingIcon: .onSecondaryContainer))
    }
    @Test func dividerAndSheetTokens() {
        #expect(MDDividerMetrics.thickness == 1 && MDDividerMetrics.color == .outlineVariant && MDDividerMetrics.listInset == 16)
        #expect(MDSheetMetrics.container == .surfaceContainerLow && MDSheetMetrics.corner == .extraLarge)
        #expect(MDSheetMetrics.headerTitle == .titleLarge && MDSheetMetrics.headerPadding == 24)
        #expect(MDScrimMetrics.color == .scrim && MDScrimMetrics.opacity == 0.32)
    }
    @MainActor @Test func containerViewsBuild() {
        _ = MDCard(.outlined) { Text(verbatim: "x") }
        _ = MDCard(.filled, padding: 0) { Text(verbatim: "x") }
        _ = MDListItem(headline: "x", supporting: "y", isSelected: true)
        _ = MDListItem(headline: "x") { Image(systemName: "person") }
        _ = MDDivider(leadingInset: MDDividerMetrics.listInset)
        _ = MDSheetHeader(title: "x").mdSheetStyle()
    }
    /// Renderiza a vista sobre fundo branco (escala 1) e devolve a luminância vermelha (0 a 1) do pixel (x, y).
    @MainActor static func redChannel<V: View>(of view: V, size: CGSize, x: Int, y: Int) -> Double? {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).background(Color.white))
        renderer.scale = 1
        guard let image = renderer.cgImage, x < image.width, y < image.height else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let drew = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
            return true
        }
        return drew ? Double(pixel[0]) / 255 : nil
    }
    /// A sombra do cartão elevated sai da forma; o recorte do conteúdo não pode apagá-la.
    @MainActor @Test func elevatedCardKeepsItsShadowOutsideTheShape() throws {
        func card(_ variant: MDCardVariant) -> some View {
            MDCard(variant) { Color.clear.frame(width: 60, height: 40) }.padding(10)
        }
        // Cartão ocupa x 10...102, y 10...82 (92 x 72); a amostra fica 1 pt abaixo da borda inferior.
        let size = CGSize(width: 112, height: 92)
        let elevated = try #require(Self.redChannel(of: card(.elevated), size: size, x: 56, y: 83))
        let filled = try #require(Self.redChannel(of: card(.filled), size: size, x: 56, y: 83))
        #expect(filled == 1)
        #expect(elevated < 0.99)
    }
}
