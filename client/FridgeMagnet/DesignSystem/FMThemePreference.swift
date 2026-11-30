import MaterialDesign

/// Escolha do tema (azul ou rosa) guardada só neste aparelho.
///
/// Só a escolha explícita é gravada: sem escolha (primeira abertura, valor antigo ou
/// ilegível no armazenamento), vale o padrão do pacote. Assim, quando o padrão mudar, quem
/// nunca escolheu acompanha e quem escolheu continua com o seu.
enum FMThemePreference {
    /// Chave do `@AppStorage` do aparelho.
    static let storageKey = "fm.deviceTheme"

    /// Tema que vale agora: a escolha guardada ou, sem ela, o padrão do pacote.
    static func resolvedTheme(_ stored: MDTheme?) -> MDTheme {
        stored ?? .defaultTheme
    }

    /// Segmentos do seletor da Casa. Calculado a cada uso: `MDSegment` não é `Sendable`.
    static var segments: [MDSegment<MDTheme>] {
        [
            MDSegment(.blue, title: FMCopy.deviceThemeBlue),
            MDSegment(.pink, title: FMCopy.deviceThemePink)
        ]
    }
}
