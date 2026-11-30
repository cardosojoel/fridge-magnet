/// Os temas do app. Cada tema é definido por uma cor-semente; as cores de cada papel saem dela.
public enum MDTheme: String, CaseIterable, Sendable, Identifiable {
    case blue
    case pink

    /// Tema usado quando nada foi escolhido.
    public static let defaultTheme: MDTheme = .blue

    public var id: String { rawValue }

    /// Cor-semente `0xRRGGBB` do tema.
    public var seed: UInt32 {
        switch self {
        case .blue: 0x0D47A1
        case .pink: 0xE91E63
        }
    }
}
