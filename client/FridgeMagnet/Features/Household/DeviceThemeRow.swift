import SwiftUI
import MaterialDesign

/// Linha da Casa que escolhe o tema (azul ou rosa) só deste aparelho. A escolha vai para o
/// armazenamento do aparelho; a raiz (`RootView`) lê a mesma chave e repinta o app inteiro.
struct DeviceThemeRow: View {
    @AppStorage(FMThemePreference.storageKey) private var storedTheme: MDTheme?

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s8) {
            Text(FMCopy.deviceThemeRowLabel)
                .mdTypography(.bodyLarge)
                .foregroundStyle(.md(.onSurface))
                // O mesmo texto já é o rótulo de acessibilidade do seletor logo abaixo.
                .accessibilityHidden(true)
            MDSegmentedButton(
                selection: Binding(
                    get: { FMThemePreference.resolvedTheme(storedTheme) },
                    set: { storedTheme = $0 }
                ),
                segments: FMThemePreference.segments,
                accessibilityLabel: FMCopy.deviceThemeRowLabel
            )
        }
    }
}
