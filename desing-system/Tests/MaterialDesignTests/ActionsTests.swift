import Testing
import SwiftUI
@testable import MaterialDesign

typealias ColorRow = (container: MDColorRole?, content: MDColorRole, outline: MDColorRole?, stateLayer: MDColorRole)
func matches(_ c: MDComponentColors, _ r: ColorRow) -> Bool {
    c.container == r.container.map { MDRoleStyle($0) } && c.content == MDRoleStyle(r.content)
        && c.outline == r.outline.map { MDRoleStyle($0) } && c.stateLayer == r.stateLayer
}

@Suite struct ActionsTests {
    @Test func buttonMetricsMatchButtonSmall() {
        #expect(MDButtonMetrics.containerHeight == 40 && MDButtonMetrics.leadingSpace == 16 && MDButtonMetrics.trailingSpace == 16)
        #expect(MDButtonMetrics.iconSize == 20 && MDButtonMetrics.iconLabelSpace == 8 && MDButtonMetrics.outlineWidth == 1)
        #expect(MDButtonMetrics.corner == .full && MDButtonMetrics.label == .labelLarge)
    }
    static let buttonRows: [(variant: MDButtonVariant, colors: ColorRow, elevation: MDElevation)] = [
        (.filled, (.primary, .onPrimary, nil, .onPrimary), .level0),
        (.tonal, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer), .level0),
        (.outlined, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant), .level0),
        (.text, (nil, .primary, nil, .primary), .level0),
        (.elevated, (.surfaceContainerLow, .primary, nil, .primary), .level1),
    ]
    @Test(arguments: buttonRows) func buttonColorsFollowTokens(row: (variant: MDButtonVariant, colors: ColorRow, elevation: MDElevation)) {
        #expect(matches(row.variant.colors, row.colors) && row.variant.colors.elevation == row.elevation)
    }
    @Test(arguments: MDButtonVariant.allCases) func disabledButtonLooksDisabled(variant: MDButtonVariant) {   // Review Focus 5
        let d = variant.colors.disabled()
        #expect(d.content == MDRoleStyle(.onSurface, opacity: 0.38) && d.elevation == .level0)
        if variant.colors.container != nil { #expect(d.container == MDRoleStyle(.onSurface, opacity: 0.10)) }
    }
    @Test func iconButtonMetrics() {
        #expect(MDIconButtonMetrics.containerSize == 40 && MDIconButtonMetrics.iconSize == 24 && MDIconButtonMetrics.corner == .full)
    }
    static let iconRows: [(variant: MDIconButtonVariant, selected: Bool?, colors: ColorRow)] = [
        (.standard, nil, (nil, .onSurfaceVariant, nil, .onSurfaceVariant)), (.standard, false, (nil, .onSurfaceVariant, nil, .onSurfaceVariant)),
        (.standard, true, (nil, .primary, nil, .primary)),
        (.filled, nil, (.primary, .onPrimary, nil, .onPrimary)), (.filled, true, (.primary, .onPrimary, nil, .onPrimary)),
        (.filled, false, (.surfaceContainer, .onSurfaceVariant, nil, .onSurfaceVariant)),
        (.tonal, nil, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer)),
        (.tonal, false, (.secondaryContainer, .onSecondaryContainer, nil, .onSecondaryContainer)),
        (.tonal, true, (.secondary, .onSecondary, nil, .onSecondary)),
        (.outlined, nil, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant)), (.outlined, false, (nil, .onSurfaceVariant, .outline, .onSurfaceVariant)),
        (.outlined, true, (.inverseSurface, .inverseOnSurface, nil, .inverseOnSurface)),
    ]
    @Test(arguments: iconRows) func iconButtonColorsFollowTokens(row: (variant: MDIconButtonVariant, selected: Bool?, colors: ColorRow)) {
        let c = row.variant.colors(isSelected: row.selected)
        #expect(matches(c, row.colors) && c.elevation == .level0)
    }
    @Test func outlinedToggleSignalsSelectionByShape() {   // Review Focus 1
        let off = MDIconButtonVariant.outlined.colors(isSelected: false), on = MDIconButtonVariant.outlined.colors(isSelected: true)
        #expect(off.outline != nil && off.container == nil)
        #expect(on.outline == nil && on.container != nil)
    }
    @MainActor @Test func iconButtonStyleAnnouncesSelectionOnlyWhenOn() {   // vale para o estilo público, não só para MDIconButton
        #expect(MDIconButtonStyle.selectionTraits(isSelected: true) == .isSelected)
        #expect(MDIconButtonStyle.selectionTraits(isSelected: false) == [])
        #expect(MDIconButtonStyle.selectionTraits(isSelected: nil) == [])
    }
    @Test func fabMetricsAndColors() {
        #expect(MDFABMetrics.size == 56 && MDFABMetrics.iconSize == 24 && MDFABMetrics.corner == .large)
        #expect(MDFABMetrics.extendedHeight == 56 && MDFABMetrics.extendedLeadingSpace == 16 && MDFABMetrics.extendedTrailingSpace == 20)
        #expect(MDFABMetrics.extendedIconLabelSpace == 12 && MDFABMetrics.screenMargin == 16 && MDFABMetrics.extendedLabel == .labelLarge)
        #expect(MDFABColors.standard == MDComponentColors(container: .md(.primaryContainer), content: .md(.onPrimaryContainer), outline: nil,
                                                          stateLayer: .onPrimaryContainer, elevation: .level3, hoveredElevation: .level4))
    }
    @MainActor @Test func actionViewsBuild() {
        _ = Button(action: {}) { MDButtonLabel(title: "x", systemImage: "plus") }.buttonStyle(.md(.filled, fullWidth: true))
        _ = MDIconButton(systemImage: "heart", accessibilityLabel: "x", variant: .outlined, isSelected: true) {}
        _ = MDIconButton(accessibilityLabel: "x", variant: .outlined, isSelected: false, action: {}) { Text(verbatim: "👍") }
        _ = Text(verbatim: "x").mdFloatingActionButton { MDFAB(systemImage: "plus", accessibilityLabel: "x") {} }
        _ = MDExtendedFAB(title: "x", systemImage: "plus") {}
    }

    /// Caixa (largura, altura) dos pixels não brancos da vista renderizada sobre branco, escala 1.
    @MainActor static func inkSize<V: View>(of view: V, side: Int) -> (width: Int, height: Int)? {
        let renderer = ImageRenderer(content: view.frame(width: CGFloat(side), height: CGFloat(side)).background(Color.white))
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drew = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drew else { return nil }
        var minX = w, maxX = -1, minY = h, maxY = -1
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4
            if pixels[i] < 250 || pixels[i + 1] < 250 || pixels[i + 2] < 250 { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
        } }
        return maxX < 0 ? (0, 0) : (maxX - minX + 1, maxY - minY + 1)
    }
    /// Emoji ou texto como ícone não vaza do quadro de 24: com letra maior que o quadro, o rótulo encolhe para caber.
    @MainActor @Test func textIconShrinksIntoTheIconFrame() throws {
        let big = Button(action: {}) { Text(verbatim: "\u{1F44D}").font(.system(size: 60)) }.buttonStyle(MDIconButtonStyle(.standard))
        let ink = try #require(Self.inkSize(of: big, side: 120))
        #expect(ink.width > 0 && ink.width <= Int(MDIconButtonMetrics.iconSize) + 2)
        #expect(ink.height <= Int(MDIconButtonMetrics.iconSize) + 2)
    }
}
