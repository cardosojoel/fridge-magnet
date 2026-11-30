import MaterialDesign
import SwiftUI

/// Regras do carrossel que não dependem do tipo dos itens, fora do tipo genérico para serem
/// chamáveis (e testáveis) sem escolher `Item`.
enum FMPhotoCarouselRules {
    /// Diâmetro do ponto do indicador de página.
    static let dotDiameter: CGFloat = 6
    /// Opacidade do papel `onSurfaceVariant` nos pontos inativos.
    static let inactiveDotOpacity: Double = 0.5

    /// O indicador de pontos só aparece com 2 ou mais itens; com 1 item é imagem única de borda
    /// a borda, sem nenhuma marcação de página (02-UI-SPEC.md, zero-um-muitos).
    static func showsPageIndicator(itemCount: Int) -> Bool {
        itemCount > 1
    }
}

/// Carrossel paginado de até 10 fotos (D-02, plano 02-06) — usado tanto pelo compose
/// (miniaturas locais recém-anexadas) quanto pelo cartão do feed (fotos remotas). Recebe dado
/// tipado (`Item: Identifiable`) e uma view por item — nenhuma lógica de tela mora aqui.
/// `ScrollView`/`scrollTargetBehavior(.paging)` em vez de `TabView(.page)` porque o estilo de
/// página nativo do `TabView` não existe no macOS: este componente precisa funcionar nas duas
/// plataformas com o mesmo código. Uma foto por página (o carrossel multi-browse do Material
/// fica de fora do desenho).
///
/// Pontos só com 2+ itens (`FMPhotoCarouselRules`): ativo em `primary`, inativos em
/// `onSurfaceVariant` a 50%, sobrepostos ao centro-inferior, a `MDSpacing.s8` da borda.
struct FMPhotoCarousel<Item: Identifiable, ItemContent: View>: View {
    let items: [Item]
    @ViewBuilder var content: (Item) -> ItemContent

    @State private var scrolledID: Item.ID?

    init(items: [Item], @ViewBuilder content: @escaping (Item) -> ItemContent) {
        self.items = items
        self.content = content
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(items) { item in
                    content(item)
                        .containerRelativeFrame(.horizontal)
                        .id(item.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $scrolledID)
        .overlay(alignment: .bottom) {
            if FMPhotoCarouselRules.showsPageIndicator(itemCount: items.count) {
                pageIndicator
            }
        }
    }

    private var currentID: Item.ID? {
        scrolledID ?? items.first?.id
    }

    private var pageIndicator: some View {
        HStack(spacing: MDSpacing.s4) {
            ForEach(items) { item in
                Circle()
                    .fill(item.id == currentID
                        ? MDRoleStyle(.primary)
                        : MDRoleStyle(.onSurfaceVariant, opacity: FMPhotoCarouselRules.inactiveDotOpacity))
                    .frame(width: FMPhotoCarouselRules.dotDiameter, height: FMPhotoCarouselRules.dotDiameter)
            }
        }
        .padding(.bottom, MDSpacing.s8)
    }
}
