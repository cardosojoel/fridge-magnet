extension MDColorScheme {
    /// O esquema pronto para o tema, o modo (claro ou escuro) e o ajuste "Aumentar contraste".
    public static func resolve(theme: MDTheme, dark: Bool, highContrast: Bool) -> MDColorScheme {
        switch (theme, dark, highContrast) {
        case (.blue, false, false): .blueLight
        case (.blue, true, false): .blueDark
        case (.blue, false, true): .blueLightHighContrast
        case (.blue, true, true): .blueDarkHighContrast
        case (.pink, false, false): .pinkLight
        case (.pink, true, false): .pinkDark
        case (.pink, false, true): .pinkLightHighContrast
        case (.pink, true, true): .pinkDarkHighContrast
        }
    }
}
