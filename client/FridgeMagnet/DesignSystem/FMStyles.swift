import FridgeMagnetShared
import MapKit
import SwiftUI

/// Fundo de tela translúcido — `.ultraThinMaterial` sobre `jkScreenBackgroundBase`
/// (01-UI-SPEC.md § Native Materials & Translucency). Toda tela usa este modificador em vez
/// de aplicar Material ad hoc, para a Fase 9 poder injetar um tint/gradiente por trás sem
/// tocar em nenhuma view individual.
private struct FMGlassBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                FMColor.jkScreenBackgroundBase
                    .overlay(.ultraThinMaterial)
                    .ignoresSafeArea()
            )
    }
}

extension View {
    func jkGlassBackground() -> some View {
        modifier(FMGlassBackground())
    }
}

/// Cartão de conteúdo agrupado — `.regularMaterial` + raio de 16 (01-UI-SPEC.md § Native
/// Materials & Translucency). Usado pelo cartão de código de convite, formulário de criar
/// casa e cada linha da lista de membros (planos seguintes).
struct FMCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        content()
            .padding(FMSpacing.md)
            .background(.regularMaterial, in: FMLayout.cardShape)
    }
}

/// CTA de largura total: fundo `jkAccent`, raio de 12, altura mínima de 44
/// (01-UI-SPEC.md § Native Materials & Translucency, § Spacing Scale exceptions).
struct FMPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(FMTypography.body)
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity, minHeight: FMLayout.minTapTarget)
            .background(FMColor.jkAccent, in: FMLayout.controlShape)
            .foregroundStyle(.white)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
    }
}

extension ButtonStyle where Self == FMPrimaryButtonStyle {
    static var jkPrimary: FMPrimaryButtonStyle { FMPrimaryButtonStyle() }
}

/// Carrossel paginado de até 10 fotos (D-02, plano 02-06) — usado tanto pelo compose
/// (miniaturas locais recém-anexadas) quanto pelo cartão do feed (fotos remotas). Recebe dado
/// tipado (`Item: Identifiable`) e uma view por item — nenhuma lógica de tela mora aqui, mesmo
/// molde de `FMCard`. `ScrollView`/`scrollTargetBehavior(.paging)` em vez de
/// `TabView(.page)` porque o estilo de página nativo do `TabView` não existe no macOS — este
/// componente precisa funcionar nas duas plataformas com o mesmo código.
///
/// O indicador de pontos só aparece com 2+ itens (com 1 item, imagem única de borda a borda,
/// sem nenhuma marcação de página — 02-UI-SPEC.md § Native Materials/zero-one-many); ponto
/// ativo em `FMColor.jkAccent`, inativos em `.secondary` a 50% de opacidade (constante nomeada
/// abaixo, não um literal solto), sobreposto ao centro-inferior a `FMSpacing.sm` da borda.
struct FMPhotoCarousel<Item: Identifiable, ItemContent: View>: View {
    let items: [Item]
    @ViewBuilder var content: (Item) -> ItemContent

    @State private var scrolledID: Item.ID?

    private static var dotDiameter: CGFloat { 6 }
    private static var inactiveDotOpacity: Double { 0.5 }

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
            if items.count > 1 {
                pageIndicator
            }
        }
    }

    private var currentID: Item.ID? {
        scrolledID ?? items.first?.id
    }

    private var pageIndicator: some View {
        HStack(spacing: FMSpacing.xs) {
            ForEach(items) { item in
                Circle()
                    .fill(item.id == currentID ? FMColor.jkAccent : Color.secondary.opacity(Self.inactiveDotOpacity))
                    .frame(width: Self.dotDiameter, height: Self.dotDiameter)
            }
        }
        .padding(.bottom, FMSpacing.sm)
    }
}

/// Esqueleto de carregamento (shimmer) — implementação de `View.jkShimmerPlaceholder(isActive:)`
/// abaixo, no mesmo molde de `FMGlassBackground` (`ViewModifier` privado + `extension View`).
///
/// A Fase 1 desenhou esse shimmer solto direto em `HouseholdView.loadingSkeleton` (3 linhas
/// de `RoundedRectangle` sobre `.regularMaterial`) sem nunca extrair um modificador
/// reutilizável — este modificador existe para o feed do mural (plano 02-05) e uma futura
/// migração da tela da casa não implementarem a mesma animação duas vezes.
///
/// Quando `isActive`: sobrepõe uma pulsação de opacidade sobre `FMColor.jkCardSurfaceBase`
/// no conteúdo redigido (`.redacted(reason: .placeholder)`); uma linha de esqueleto não é
/// conteúdo real, então fica `.accessibilityHidden(true)` para o VoiceOver não a anunciar.
/// Quando inativo, devolve o conteúdo intocado.
private struct FMShimmerPlaceholder: ViewModifier {
    let isActive: Bool
    @State private var isAnimating = false

    /// Duração de um ciclo completo (escurecer + clarear) do pulso de shimmer — constante
    /// nomeada, nunca um literal solto na chamada de `.animation(...)`.
    private static let cycleDuration: TimeInterval = 1.2
    private static let minOpacity: Double = 0.35
    private static let maxOpacity: Double = 0.85

    func body(content: Content) -> some View {
        if isActive {
            content
                .redacted(reason: .placeholder)
                .background(
                    FMLayout.cardShape
                        .fill(FMColor.jkCardSurfaceBase)
                        .opacity(isAnimating ? Self.maxOpacity : Self.minOpacity)
                )
                .accessibilityHidden(true)
                .onAppear { isAnimating = true }
                .animation(
                    .easeInOut(duration: Self.cycleDuration).repeatForever(autoreverses: true),
                    value: isAnimating
                )
        } else {
            content
        }
    }
}

extension View {
    /// Aplica o esqueleto de carregamento (`jkShimmerPlaceholder`) quando `isActive`;
    /// devolve o conteúdo intocado quando não. Usado pelo estado `.loading` do feed do
    /// mural (plano 02-05).
    func jkShimmerPlaceholder(isActive: Bool) -> some View {
        modifier(FMShimmerPlaceholder(isActive: isActive))
    }
}

/// Trecho de mapa da localização de um recado publicado (D-12, plano 02-10) — recebe
/// latitude e longitude, não o DTO inteiro: um componente do design system não precisa
/// conhecer a forma da DTO de rede. Mapa SwiftUI pós-WWDC23 (inicializadora de posição +
/// construtor de conteúdo com marcador — nunca a inicializadora antiga de região vinculada
/// nem os tipos de anotação depreciados), com altura fixa do token e recorte no raio de
/// **controle** (é um elemento pequeno dentro de um cartão, não um cartão próprio).
///
/// Duas escolhas fixadas pelo 02-UI-SPEC.md § Addendum: a prévia é somente-leitura por
/// decisão — toque e gesto desabilitados, sem nenhum caminho para o app de mapas do sistema
/// neste adendo (arrastar sobre o mapa rola o feed); e a alternativa de imagem estática
/// renderizada e cacheada fica registrada como otimização futura, para quando o volume real
/// de recados com localização justificar (Pitfall 4 do 02-ADDENDUM-RESEARCH.md).
struct FMLocationPreview: View {
    let lat: Double
    let lng: Double

    /// Span da região inicial centrada na coordenada guardada — ~1km de contexto urbano,
    /// valor do exemplo de referência do research; constante nomeada, não literal solto.
    private static let regionSpanDelta: CLLocationDegrees = 0.01

    var body: some View {
        Map(initialPosition: .region(region)) {
            Marker("", coordinate: coordinate)
        }
        .allowsHitTesting(false)
        .frame(height: FMLayout.locationPreviewHeight)
        .clipShape(FMLayout.controlShape)
    }

    private var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    private var region: MKCoordinateRegion {
        MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: Self.regionSpanDelta, longitudeDelta: Self.regionSpanDelta)
        )
    }
}

/// Linha de compose da localização escolhida (D-12, plano 02-10) — pino preenchido tingido
/// com o token de destaque (§Color do 02-UI-SPEC.md autoriza destaque **exatamente** aqui:
/// seleção confirmada em tempo de compose, mesmo papel do chip de menção), campo de texto
/// editável pré-preenchido com o nome do lugar escolhido, e botão de limpar com o glifo de
/// "x" em círculo em tratamento neutro `.secondary` — mesmo precedente de remover uma foto
/// anexada: é edição desfazível antes de postar, não remoção de dado real; o token
/// destrutivo nunca entra neste componente.
struct FMLocationField: View {
    let text: String
    let onTextChange: (String) -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: FMSpacing.sm) {
            Image(systemName: "mappin.circle.fill")
                .foregroundStyle(FMColor.jkAccent)

            TextField(
                FMCopy.muralComposeLocationPlaceholder,
                text: Binding(get: { text }, set: onTextChange)
            )
            .font(FMTypography.body)
            .lineLimit(1)

            Button(action: onClear) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .frame(minWidth: FMLayout.minTapTarget, minHeight: FMLayout.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(FMCopy.muralComposeRemoveLocationAccessibilityLabel)
        }
    }
}

/// Linha de compose do lembrete escolhido (D-16, plano 02-15) — espelho declarado de
/// `FMLocationField` logo acima, com DUAS diferenças de contrato: o texto é um RESUMO
/// derivado do par (data/hora + antecedência), não editável — não é um rótulo que a
/// pessoa escreve, ao contrário do campo de localização —, e o toque no resumo REABRE a
/// folha de configuração pré-preenchida. Sino preenchido tingido com o token de destaque
/// `jkAccent`: o `02-UI-SPEC.md` § Addendum 3 autoriza **exatamente** este uso novo de
/// destaque neste adendo (seleção confirmada em tempo de compose, mesmo papel do pino de
/// localização). Botão de limpar com "x" em círculo em tratamento neutro `.secondary`,
/// área de toque mínima e rótulo de acessibilidade da tabela de cópia — o tratamento
/// destrutivo nunca entra neste componente: limpar antes de postar é edição desfazível,
/// não remoção de dado real.
struct FMReminderField: View {
    let summary: String
    let onTapSummary: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: FMSpacing.sm) {
            Button(action: onTapSummary) {
                HStack(spacing: FMSpacing.sm) {
                    Image(systemName: "bell.fill")
                        .foregroundStyle(FMColor.jkAccent)

                    Text(summary)
                        .font(FMTypography.body)
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onClear) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .frame(minWidth: FMLayout.minTapTarget, minHeight: FMLayout.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(FMCopy.muralComposeRemoveReminderAccessibilityLabel)
        }
    }
}
