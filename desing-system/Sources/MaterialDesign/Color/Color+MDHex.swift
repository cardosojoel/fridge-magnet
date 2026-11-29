import SwiftUI

extension Color {
    /// Cor sRGB a partir de `0xRRGGBB`, com opacidade opcional.
    public init(mdHex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((mdHex >> 16) & 0xFF) / 255,
            green: Double((mdHex >> 8) & 0xFF) / 255,
            blue: Double(mdHex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
