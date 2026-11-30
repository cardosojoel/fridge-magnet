/// Plataforma em que o pacote está rodando; separa as poucas medidas que diferem entre iOS e macOS.
public enum MDPlatform: Sendable, Equatable {
    case iOS
    case macOS

    /// `.macOS` quando compilado para macOS; `.iOS` nos demais casos.
    public static var current: MDPlatform {
        #if os(macOS)
        return .macOS
        #else
        return .iOS
        #endif
    }
}
