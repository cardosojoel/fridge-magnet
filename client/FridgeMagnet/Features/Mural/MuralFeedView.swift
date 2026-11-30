import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Feed do mural (MURAL-05) — os seis estados de lista do `02-UI-SPEC.md`: carregando
/// (esqueleto), vazio, erro (preservando a última lista boa), populado, carregando-mais e
/// falha-ao-carregar-mais. `List`, nunca a dupla scroll-container+pilha do plano 01-10 (mesmo
/// motivo: pull-to-refresh e o gatilho de rolagem infinita só existem nativos em `List`).
///
/// FAB de compose (modo novo) e menu de overflow de `RecadoCard` (Editar → modo edição,
/// Apagar → `deleteRecado` seguido de `reloadFromTop()`) ligados à folha real de
/// `ComposeRecadoView` desde a Task 3 do plano 02-05.
struct MuralFeedView: View {
    @State private var viewModel = MuralFeedViewModel()
    /// Volta do app para a frente: dispara a poda dos lembretes pelo conjunto vivo (A10).
    @Environment(\.scenePhase) private var scenePhase
    @State private var isComposePresented = false
    @State private var editingRecado: RecadoDTO?
    /// Recado aberto no detalhe (plano 02-07 Task 3) — `.sheet(item:)` em vez de um par
    /// `Bool`+recado guardado à parte, já que `RecadoDTO` ganhou `Identifiable` aditivo
    /// (`RecadoCard.swift`). Ao fechar, `viewModel.reloadFromTop()` roda pra contagem de
    /// comentários e resumo de reação do cartão refletirem o que foi feito no detalhe.
    @State private var selectedRecado: RecadoDTO?
    /// Há conteúdo rolado por baixo da barra superior (acende a sombra de "rolado" do Material).
    @State private var isScrolled = false
    /// Só a ação "Apagar" do menu de overflow passa por aqui — `MuralFeedViewModel` não
    /// expõe um método de apagar (fora do `<files>` da Task 3 do plano, que não volta a
    /// tocar `MuralFeedViewModel.swift`), então a chamada mora nesta view, sempre seguida de
    /// `viewModel.reloadFromTop()` em caso de sucesso.
    private let apiClient = APIClient()
    /// Agendador de lembrete local (D-16, plano 02-15) — instância própria, como a de
    /// `apiClient` acima: o agendador não guarda estado, e o caminho de apagar mora nesta
    /// view (não no view-model), então a remoção do lembrete do recado apagado mora aqui
    /// também.
    private let reminderScheduler = RecadoReminderScheduler()

    /// Atalho do botão de criar recado no Mac (Command + N).
    static let composeShortcutKey: KeyEquivalent = "n"

    /// Espaço reservado embaixo da lista para o botão flutuante: altura do botão mais as
    /// margens de 16 de cima e de baixo.
    static let fabClearance: CGFloat = MDFABMetrics.size + 2 * MDFABMetrics.screenMargin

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
        // O botão flutuante fica por cima do fim da lista: sem esta margem, o último cartão
        // não teria como rolar para fora de baixo dele.
        .contentMargins(.bottom, Self.fabClearance, for: .scrollContent)
        // Animação padrão de remoção da lista, atrelada à contagem de itens do fluxo e do
        // bloco — é o que dá a remoção animada ao arquivar (D-15) sem trazer o framework
        // de interface para dentro do view-model (`<planner_assumptions>` item 3 do plano
        // 02-12). Nenhum aviso flutuante e nenhum desfazer: o diálogo de confirmação é a
        // rede de segurança, e desfazer seria um desarquivamento no cliente, que D-15
        // reserva ao admin.
        .animation(.default, value: viewModel.items.count + viewModel.pinnedItems.count)
        .safeAreaInset(edge: .top, spacing: 0) {
            MDTopAppBar(title: FMCopy.muralFeedTitle, isScrolled: isScrolled)
        }
        .fmTracksTopBarScroll($isScrolled)
        .mdBackground()
        .task {
            await viewModel.load()
        }
        // A10: o app que volta para a frente com o Mural aberto não roda a `.task` de novo,
        // então a poda dos lembretes de recado apagado ou arquivado em outro aparelho também
        // roda aqui, sem recarregar o feed. Sem `initial: true`: na abertura, a `.task` acima
        // já carrega e poda.
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await viewModel.pruneOrphanReminders() }
            }
        }
        .refreshable {
            await viewModel.reloadFromTop()
        }
        .mdFloatingActionButton {
            composeFAB
        }
        // Apresentação do compose por plataforma (D-13, plano 02-13): tela cheia no iOS; no
        // macOS, onde a apresentação em tela cheia não existe no framework, a mesma view é
        // apresentada como folha grande — as dimensões mínimas moram dentro de
        // `ComposeRecadoView` (quem apresenta escolhe como apresentar; a tela sabe de quanto
        // espaço precisa). O conteúdo é literalmente o mesmo nos dois ramos — a montagem por
        // modo (novo/edição) não é duplicada.
        #if os(iOS)
        .fullScreenCover(isPresented: $isComposePresented) {
            composeSheet
        }
        #elseif os(macOS)
        .sheet(isPresented: $isComposePresented) {
            composeSheet
        }
        #endif
        .sheet(item: $selectedRecado, onDismiss: {
            Task { await viewModel.reloadFromTop() }
        }) { recado in
            RecadoDetailView(recado: recado, photoURLs: viewModel.photoURLs(for: recado.id), apiClient: apiClient)
        }
    }

    /// Modo novo quando `editingRecado` é `nil` (FAB), modo edição quando não é (item
    /// "Editar" do menu de overflow, com o texto atual pré-preenchido). No sucesso: modo
    /// novo insere localmente o recado no topo do feed sem recarregar; modo edição recarrega
    /// a primeira página, já que o cartão editado pode não ser mais o primeiro.
    @ViewBuilder
    private var composeSheet: some View {
        if let editingRecado {
            // A localização inicial acompanha o `initialText` (plano 02-10): a rota de PATCH
            // tem semântica de substituição para a localização — sem o pré-preenchimento,
            // salvar uma edição apagaria a localização existente em silêncio.
            // A pré-carga do lembrete guardado (D-16, plano 02-15) segue a semântica de
            // PRESENÇA do plano 02-14: é o que mantém a marca de "mexeu nesta sessão"
            // desligada quando ninguém mexeu — sem ela, a folha de configuração abriria
            // vazia num recado que tem lembrete, e qualquer toque no lembrete depois
            // disso mandaria um par novo em vez de preservar o guardado.
            // As menções também vêm pré-carregadas (A11): o seletor abre marcado, e salvar
            // sem mexer nele não fala de menção.
            ComposeRecadoView(
                mode: .editing(recadoID: editingRecado.id),
                initialText: editingRecado.text ?? "",
                initialLocation: editingRecado.location,
                initialReminder: editingRecado.eventAt.flatMap { eventAt in
                    editingRecado.remindOffsetSeconds.map {
                        ComposeRecadoViewModel.SelectedReminder(eventAt: eventAt, remindOffsetSeconds: $0)
                    }
                },
                initialMentions: editingRecado.mentions
            ) { _ in
                Task { await viewModel.reloadFromTop() }
            }
        } else {
            ComposeRecadoView(mode: .new) { recado in
                // `insertLocally` é assíncrono desde o plano 02-15 (agenda o lembrete
                // local do recado recém-postado no aparelho do autor) — a closure de
                // sucesso do compose continua síncrona, então o salto é daqui.
                Task { await viewModel.insertLocally(recado) }
            }
        }
    }

    /// Cartões de esqueleto de carregamento (`02-UI-SPEC.md` "loading | feed").
    private var loadingSkeleton: some View {
        ForEach(0..<FMSkeleton.rowCount, id: \.self) { _ in
            FMSkeletonCard(height: FMSkeleton.feedCardHeight)
                .plainRow()
        }
    }

    /// `02-UI-SPEC.md` "empty | feed" — título + corpo, `MDSpacing.s48` acima. Idêntico em
    /// qualquer contagem que chegue a zero, seja carga inicial ou depois de apagar o último
    /// recado.
    private var emptyState: some View {
        VStack(spacing: MDSpacing.s8) {
            Text(FMCopy.muralFeedEmptyHeading)
                .mdTypography(.titleLarge)
                .foregroundStyle(.md(.onSurface))
            Text(FMCopy.muralFeedEmptyBody)
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, MDSpacing.s48)
        .plainRow()
    }

    /// `02-UI-SPEC.md` "populated | feed" + "partial | feed (load-more in flight/failed)" —
    /// cada linha do fluxo dispara `loadNextPage()` quando é a última carregada (gatilho de
    /// rolagem infinita, `shouldTriggerNextPage(after:)` decide isso no view model, não
    /// aqui). Acima do fluxo, o bloco de fixados (D-14): mesmo `RecadoCard` completo e
    /// interativo, sem cabeçalho de seção, sem separador e sem nenhum enfeite novo — o selo
    /// do próprio cartão é o sinal (contrato do Adendo 2). Com o bloco vazio, nada é
    /// renderizado. Os cartões do bloco NÃO disparam o gatilho de rolagem infinita — esse
    /// gatilho continua atrelado só à última linha do fluxo paginado.
    @ViewBuilder
    private func loadedContent(items: [RecadoDTO]) -> some View {
        ForEach(viewModel.pinnedItems, id: \.id) { recado in
            recadoCard(for: recado)
                .plainRow()
        }

        ForEach(items, id: \.id) { recado in
            recadoCard(for: recado)
                .plainRow()
                .task {
                    if viewModel.shouldTriggerNextPage(after: recado.id) {
                        await viewModel.loadNextPage()
                    }
                }
        }

        pageStateFooter
    }

    /// Construção única do cartão, compartilhada pelo bloco de fixados e pelo fluxo — as
    /// closures de fixar/desafixar/arquivar ligadas aos métodos de ação do view-model
    /// (Task 2 do plano 02-12), e a mensagem de erro inline pelo mesmo critério já
    /// existente (só no cartão cujo id bate com o alvo do erro), agora servindo os dois
    /// tipos de erro (reação e ação de menu).
    private func recadoCard(for recado: RecadoDTO) -> some View {
        RecadoCard(
            recado: recado,
            photoURLs: viewModel.photoURLs(for: recado.id),
            onEdit: { editingRecado = $0; isComposePresented = true },
            onDelete: handleDelete,
            onReact: { kind in
                Task { await viewModel.toggleReaction(recadoID: recado.id, kind: kind) }
            },
            onPin: { target in
                Task { await viewModel.pin(recadoID: target.id) }
            },
            onUnpin: { target in
                Task { await viewModel.unpin(recadoID: target.id) }
            },
            onArchive: { target in
                Task { await viewModel.archive(recadoID: target.id) }
            },
            inlineErrorMessage: viewModel.actionErrorRecadoID == recado.id ? viewModel.actionErrorMessage : nil,
            onOpenDetail: { selectedRecado = recado }
        )
    }

    @ViewBuilder
    private var pageStateFooter: some View {
        switch viewModel.pageState {
        case .loadingMore:
            ProgressView()
                .frame(maxWidth: .infinity)
                .plainRow()
        case .failed(let message):
            VStack(spacing: MDSpacing.s8) {
                Text(message)
                    .mdTypography(.bodyMedium)
                    .foregroundStyle(.md(.error))
                Button(FMCopy.retryButtonLabel) {
                    Task { await viewModel.retryNextPage() }
                }
                .buttonStyle(.md(.text))
            }
            .frame(maxWidth: .infinity)
            .plainRow()
        case .idle, .exhausted:
            EmptyView()
        }
    }

    /// `02-UI-SPEC.md` "error | feed" — mensagem + "Tentar de novo" inline; quando
    /// `lastGood` não é nulo, mostra a lista preservada abaixo em vez de uma tela vazia
    /// (nunca navega para fora da tela).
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

    /// O atalho Command N continua vivo com o compose ou o detalhe abertos (o botão está por
    /// baixo da folha, mas o atalho é da janela): nesses casos ele não faz nada.
    static func canStartCompose(isComposePresented: Bool, hasOpenDetail: Bool) -> Bool {
        !isComposePresented && !hasOpenDetail
    }

    private var composeFAB: some View {
        MDFAB(systemImage: "plus", accessibilityLabel: FMCopy.muralComposeAccessibilityLabel) {
            guard Self.canStartCompose(isComposePresented: isComposePresented, hasOpenDetail: selectedRecado != nil) else { return }
            editingRecado = nil
            isComposePresented = true
        }
        .keyboardShortcut(Self.composeShortcutKey, modifiers: .command)
    }

    private func handleDelete(_ recado: RecadoDTO) {
        Task {
            do {
                try await apiClient.deleteRecado(id: recado.id)
                // D-16 (T-02-95): o lembrete pendente do recado apagado sai DESTE
                // aparelho junto com o recado — a reconciliação nunca remove por
                // ausência no lote, então a remoção explícita mora aqui.
                reminderScheduler.cancelReminder(recadoID: recado.id)
                await viewModel.reloadFromTop()
            } catch {
                // O 02-UI-SPEC.md não define uma mensagem própria para "apagar falhou" fora
                // do compose — falha silenciosa aqui, o recado continua visível no feed
                // (reloadFromTop() só roda em caso de sucesso).
            }
        }
    }
}

private extension View {
    /// Esconde o chrome padrão de linha de `List` — mesmo helper de `HouseholdView.swift`,
    /// redeclarado aqui porque `private extension` é escopado por arquivo.
    func plainRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

#Preview {
    MuralFeedView()
}
