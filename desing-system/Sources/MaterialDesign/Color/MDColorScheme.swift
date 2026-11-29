/// Um esquema de cores: um valor `0xRRGGBB` (sem alfa) para cada um dos 34 papéis.
/// As constantes de cada tema chegam na Task 3, por um arquivo gerado que chama o inicializador memberwise.
public struct MDColorScheme: Sendable, Hashable {
    public let primary: UInt32
    public let onPrimary: UInt32
    public let primaryContainer: UInt32
    public let onPrimaryContainer: UInt32
    public let secondary: UInt32
    public let onSecondary: UInt32
    public let secondaryContainer: UInt32
    public let onSecondaryContainer: UInt32
    public let tertiary: UInt32
    public let onTertiary: UInt32
    public let tertiaryContainer: UInt32
    public let onTertiaryContainer: UInt32
    public let error: UInt32
    public let onError: UInt32
    public let errorContainer: UInt32
    public let onErrorContainer: UInt32
    public let surface: UInt32
    public let surfaceDim: UInt32
    public let surfaceBright: UInt32
    public let surfaceContainerLowest: UInt32
    public let surfaceContainerLow: UInt32
    public let surfaceContainer: UInt32
    public let surfaceContainerHigh: UInt32
    public let surfaceContainerHighest: UInt32
    public let onSurface: UInt32
    public let surfaceVariant: UInt32
    public let onSurfaceVariant: UInt32
    public let outline: UInt32
    public let outlineVariant: UInt32
    public let inverseSurface: UInt32
    public let inverseOnSurface: UInt32
    public let inversePrimary: UInt32
    public let scrim: UInt32
    public let shadow: UInt32

    /// Valor do papel pedido.
    public subscript(role: MDColorRole) -> UInt32 {
        switch role {
        case .primary: primary
        case .onPrimary: onPrimary
        case .primaryContainer: primaryContainer
        case .onPrimaryContainer: onPrimaryContainer
        case .secondary: secondary
        case .onSecondary: onSecondary
        case .secondaryContainer: secondaryContainer
        case .onSecondaryContainer: onSecondaryContainer
        case .tertiary: tertiary
        case .onTertiary: onTertiary
        case .tertiaryContainer: tertiaryContainer
        case .onTertiaryContainer: onTertiaryContainer
        case .error: error
        case .onError: onError
        case .errorContainer: errorContainer
        case .onErrorContainer: onErrorContainer
        case .surface: surface
        case .surfaceDim: surfaceDim
        case .surfaceBright: surfaceBright
        case .surfaceContainerLowest: surfaceContainerLowest
        case .surfaceContainerLow: surfaceContainerLow
        case .surfaceContainer: surfaceContainer
        case .surfaceContainerHigh: surfaceContainerHigh
        case .surfaceContainerHighest: surfaceContainerHighest
        case .onSurface: onSurface
        case .surfaceVariant: surfaceVariant
        case .onSurfaceVariant: onSurfaceVariant
        case .outline: outline
        case .outlineVariant: outlineVariant
        case .inverseSurface: inverseSurface
        case .inverseOnSurface: inverseOnSurface
        case .inversePrimary: inversePrimary
        case .scrim: scrim
        case .shadow: shadow
        }
    }
}
