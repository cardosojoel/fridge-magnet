// Origem: contêiner de navegação adaptável do desenho do pacote
// (docs/superpowers/specs/2026-11-29-material-design-system-design.md, "Aplicação nas telas"); não vem de token do material-web.
import SwiftUI

/// Contêiner de navegação adaptável: barra embaixo em largura compacta, trilho à esquerda em largura regular
/// e sempre no Mac. Todos os destinos ficam vivos; só o selecionado aparece e recebe toque, leitura de tela, atalho e foco de teclado,
/// de modo que trocar de destino não recarrega a tela nem perde a rolagem.
public struct MDNavigationContainer<ID: Hashable & Sendable, Content: View>: View {
    @Binding private var selection: ID
    private let destinations: [MDNavigationDestination<ID>]
    private let content: (ID) -> Content

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    public init(
        selection: Binding<ID>,
        destinations: [MDNavigationDestination<ID>],
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        _selection = selection
        self.destinations = destinations
        self.content = content
    }

    private var sizeClass: UserInterfaceSizeClass? {
        #if os(iOS)
        horizontalSizeClass
        #else
        nil
        #endif
    }

    public var body: some View {
        let variant = MDNavigationLayout.variant(horizontalSizeClass: sizeClass, platform: .current)
        // A mesma estrutura nas duas variantes, para os destinos não serem recriados quando a largura muda.
        HStack(spacing: 0) {
            if variant == .rail {
                MDNavigationRail(selection: $selection, destinations: destinations)
            }
            pages
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if variant == .bar {
                MDNavigationBar(selection: $selection, destinations: destinations)
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private var pages: some View {
        let visible = MDNavigationLayout.visibleID(selection: selection, ids: destinations.map(\.id))
        return ZStack {
            ForEach(destinations) { destination in
                let isVisible = destination.id == visible
                let visibility = MDNavigationLayout.visibility(isVisible: isVisible)
                content(destination.id)
                    .opacity(visibility.opacity)
                    .allowsHitTesting(visibility.allowsHitTesting)
                    .accessibilityHidden(visibility.accessibilityHidden)
                    .disabled(visibility.controlsDisabled)
                    .zIndex(isVisible ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
