import SwiftUI
#if DEBUG
import MaterialDesign
#endif

/// Telas que a Casa empurra na própria pilha. Por serem valores (e não destinos escritos no
/// próprio link), a pilha da Casa fica num `NavigationPath` que o app consegue esvaziar: é o
/// que faz o toque repetido na aba da Casa voltar à raiz.
enum HouseholdRoute: Hashable, Sendable {
    case archived
    #if DEBUG
    case catalog
    #endif

    /// Tela de cada rota.
    @MainActor @ViewBuilder
    static func destination(for route: HouseholdRoute) -> some View {
        switch route {
        case .archived:
            ArchivedRecadosView()
        #if DEBUG
        case .catalog:
            MDCatalogView()
        #endif
        }
    }
}
