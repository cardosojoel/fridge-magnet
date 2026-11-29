import SwiftUI

extension EnvironmentValues {
    /// Tema de cor valendo para a árvore de views. Sem escolha, vale o tema padrão.
    @Entry public var mdTheme: MDTheme = .defaultTheme
    /// Força o alto contraste (sim ou não). `colorSchemeContrast` é só leitura; o catálogo e os
    /// testes forçam o contraste por aqui. `nil` segue o ajuste "Aumentar contraste" do sistema.
    @Entry public var mdHighContrastOverride: Bool? = nil
}

extension MDColorScheme {
    /// O esquema que vale no ambiente: tema de `mdTheme`, escuro quando `colorScheme == .dark`,
    /// alto contraste pelo override ou, sem ele, pelo ajuste do sistema.
    public static func resolve(in environment: EnvironmentValues) -> MDColorScheme {
        resolve(
            theme: environment.mdTheme,
            dark: environment.colorScheme == .dark,
            highContrast: environment.mdHighContrastOverride ?? (environment.colorSchemeContrast == .increased)
        )
    }
}
