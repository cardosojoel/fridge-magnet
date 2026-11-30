import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Tela Arquivados do admin (D-15, plano 02-12) — alcançada pela linha de navegação da aba
/// Casa (`HouseholdView`), que só renderiza para admin; a defesa real é o 403 do servidor
/// nas duas rotas (plano 02-11). Mora em `Features/Mural/` junto do resto do domínio de
/// recado (`<planner_assumptions>` item 2 do plano): quem for mexer no cartão de recado
/// encontra as duas renderizações lado a lado.
///
/// O título "Arquivados" mora na barra do sistema (`navigationTitle`, com o botão de voltar e o
/// gesto de sempre), não numa linha da lista.
///
/// Quatro estados do contrato (`02-UI-SPEC.md` § Addendum 2, `archived-list`): carregando
/// (3 esqueletos), vazio, populado (cartões simplificados, do mais recentemente arquivado
/// para o mais antigo — ordem do servidor), e erro com tentar de novo inline preservando a
/// última lista boa.
///
/// O **cartão simplificado** leva, nesta ordem: cabeçalho do autor (nome + horário
/// relativo, igual ao do feed), carrossel de foto quando há foto (mesmo componente, mesma
/// proporção quadrada e mesmo recorte de cantos do cartão do feed), texto cortado em 5
/// linhas **sem** botão de expandir (é superfície de contexto para decidir, não superfície
/// de leitura), e um único botão de ação — Desarquivar, botão de texto do Material (o único
/// CTA da tela). Ficam
/// deliberadamente de fora: barra de reações, prévia de comentários, chips de menção e menu
/// de overflow.
struct ArchivedRecadosView: View {
    @State private var viewModel = ArchivedRecadosViewModel()

    /// Título da tela, na barra de navegação do sistema.
    static let navigationTitleText = FMCopy.muralArchivedTitle

    var body: some View {
        List {
            switch viewModel.state {
            case .loading:
                loadingSkeleton
            case .loaded(let items):
                if items.isEmpty {
                    emptyState
                } else {
                    loadedContent(items: items)
                }
            case .error(let message, let lastGood):
                errorContent(message: message, lastGood: lastGood)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        // Animação padrão de remoção da lista ao desarquivar — mesma técnica do feed:
        // declarada na view, atrelada à contagem de itens, sem o view-model depender do
        // framework de interface.
        .animation(.default, value: loadedCount)
        .navigationTitle(Self.navigationTitleText)
        .mdBackground()
        #if os(iOS)
        .toolbarBackground(MDRoleStyle(.surface), for: .navigationBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        #endif
        .task {
            await viewModel.load()
        }
    }

    /// Contagem usada só como gatilho da animação de remoção.
    private var loadedCount: Int {
        if case .loaded(let items) = viewModel.state {
            return items.count
        }
        return 0
    }

    /// Cartões de esqueleto de carregamento — mesma convenção do feed
    /// (`02-UI-SPEC.md` "loading | archived-list").
    private var loadingSkeleton: some View {
        ForEach(0..<FMSkeleton.rowCount, id: \.self) { _ in
            FMSkeletonCard(height: FMSkeleton.feedCardHeight)
                .plainRow()
        }
    }

    /// `02-UI-SPEC.md` "empty | archived-list" — título e corpo do estado vazio.
    private var emptyState: some View {
        VStack(spacing: MDSpacing.s8) {
            Text(FMCopy.muralArchivedEmptyHeading)
                .mdTypography(.titleLarge)
                .foregroundStyle(.md(.onSurface))
            Text(FMCopy.muralArchivedEmptyBody)
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, MDSpacing.s48)
        .plainRow()
    }

    @ViewBuilder
    private func loadedContent(items: [RecadoDTO]) -> some View {
        ForEach(items, id: \.id) { recado in
            archivedCard(recado)
                .plainRow()
        }
    }

    /// `02-UI-SPEC.md` "error | archived-list" — mensagem + tentar de novo inline,
    /// preservando a última lista boa quando havia uma; nunca navega para fora da tela.
    @ViewBuilder
    private func errorContent(message: String, lastGood: [RecadoDTO]?) -> some View {
        if let lastGood, !lastGood.isEmpty {
            loadedContent(items: lastGood)
        }

        VStack(spacing: MDSpacing.s8) {
            Text(message)
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.error))
            Button(FMCopy.retryButtonLabel) {
                Task { await viewModel.load() }
            }
            .buttonStyle(.md(.text))
        }
        .frame(maxWidth: .infinity)
        .plainRow()
    }

    // MARK: - Cartão simplificado

    private func archivedCard(_ recado: RecadoDTO) -> some View {
        MDCard(.filled) {
            VStack(alignment: .leading, spacing: MDSpacing.s8) {
                cardHeader(recado)

                if !recado.photos.isEmpty {
                    photoCarousel(recado)
                }

                if let text = recado.text, !text.isEmpty {
                    Text(text)
                        .mdTypography(.bodyLarge)
                        .foregroundStyle(.md(.onSurface))
                        .lineLimit(5)
                }

                unarchiveButton(recado)
                    .padding(.top, MDSpacing.s4)

                if viewModel.actionErrorRecadoID == recado.id, let actionErrorMessage = viewModel.actionErrorMessage {
                    Text(actionErrorMessage)
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(.md(.error))
                }
            }
        }
    }

    /// Cabeçalho do autor — nome e horário relativo, igual ao do cartão do feed. Sem menu
    /// de overflow: o único ponto de ação do cartão é o botão de desarquivar abaixo.
    private func cardHeader(_ recado: RecadoDTO) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(recado.authorDisplayName ?? FMCopy.householdUnnamedMember)
                .mdTypography(.titleMedium)
                .foregroundStyle(.md(.onSurface))
                .lineLimit(1)

            Text(recado.createdAt, style: .relative)
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))

            Spacer()
        }
    }

    /// Único botão de ação por cartão — a cópia de desarquivar com o glifo de retorno, em
    /// botão de texto do Material (CTA solitário da tela).
    private func unarchiveButton(_ recado: RecadoDTO) -> some View {
        Button {
            Task { await viewModel.unarchive(recadoID: recado.id) }
        } label: {
            MDButtonLabel(title: FMCopy.muralArchivedUnarchiveCTA, systemImage: "arrow.uturn.backward")
        }
        .buttonStyle(.md(.text))
    }

    /// Mesmo componente, mesma proporção quadrada e mesmo recorte de cantos do cartão do
    /// feed — borda a borda dentro do `MDCard`, compensando o recuo interno do cartão.
    private func photoCarousel(_ recado: RecadoDTO) -> some View {
        FMPhotoCarousel(items: viewModel.photoURLs(for: recado.id)) { photo in
            AsyncImage(url: photo.downloadURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .empty:
                    FMPhotoPlaceholder()
                case .failure:
                    Color.clear
                @unknown default:
                    Color.clear
                }
            }
            .clipped()
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(MDRoundedShape(MDCardMetrics.corner, edges: .top))
        .padding(.top, -MDCardMetrics.padding)
        .padding(.horizontal, -MDCardMetrics.padding)
    }
}

private extension View {
    /// Esconde o chrome padrão de linha de `List` — mesmo helper das outras telas,
    /// redeclarado aqui porque `private extension` é escopado por arquivo.
    func plainRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

#Preview {
    ArchivedRecadosView()
}
