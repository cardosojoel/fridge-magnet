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
}
