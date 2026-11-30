#if DEBUG
import SwiftUI
import MaterialDesign

/// Atalho de depuração da Casa para o catálogo de peças do design system. Só existe em DEBUG.
struct DebugCatalogRow: View {
    init() {}

    var body: some View {
        NavigationLink {
            MDCatalogView()
        } label: {
            Label(FMCopy.debugCatalogRowLabel, systemImage: "paintpalette")
        }
    }
}
#endif
