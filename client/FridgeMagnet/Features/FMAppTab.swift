import SwiftUI
import MaterialDesign

/// Destinos de nível superior de quem já tem casa: Mural primeiro (uso diário) e Casa
/// depois (administração). A Agenda entra como terceiro destino.
enum FMAppTab: Hashable, Sendable, CaseIterable {
    case mural
    case casa

    /// Destinos do contêiner de navegação, nesta ordem (⌘1, ⌘2). Calculado a cada uso:
    /// `MDNavigationDestination` não fica em `static let`.
    static var destinations: [MDNavigationDestination<FMAppTab>] {
        [
            MDNavigationDestination(.mural, title: FMCopy.muralTabLabel, systemImage: "rectangle.stack"),
            MDNavigationDestination(.casa, title: FMCopy.householdTabLabel, systemImage: "house.fill")
        ]
    }

    /// Seleção que avisa quando o toque cai na aba que já estava selecionada. Os itens do
    /// contêiner do Material só fazem `selection = destino`; com a aba nativa, esse mesmo
    /// gesto voltava à raiz da pilha da aba. `onReselect` recebe a aba tocada de novo; trocar
    /// de aba não dispara nada.
    @MainActor
    static func selection(
        _ selection: Binding<FMAppTab>,
        onReselect: @escaping @MainActor (FMAppTab) -> Void
    ) -> Binding<FMAppTab> {
        Binding(
            get: { selection.wrappedValue },
            set: { newValue in
                if newValue == selection.wrappedValue { onReselect(newValue) }
                selection.wrappedValue = newValue
            }
        )
    }
}
