import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Tela da casa — nome e lista de membros (IDENT-03/IDENT-04/IDENT-05), com os três estados
/// obrigatórios do 01-UI-SPEC.md: carregando (esqueleto), carregado (cópia no singular com 1
/// membro, plural de 2 a 10, parando de crescer em 10 sem chrome especial) e erro (Tentar de
/// novo inline, preservando a última lista boa quando houver uma).
///
/// O botão Convidar (plano 01-09) só renderiza quando `household.myRole == .admin` — isso é
/// conveniência de UI (T-09-02), a linha de defesa real é o 403 do `RequireRoleMiddleware`
/// no servidor (plano 01-06). `HouseholdViewModel` busca a lista real de
/// `GET /households/current/members`, que já suporta 2–10 membros sem trocar a chamada de
/// rede desde o plano 01-07.
///
/// Plano 01-10 (IDENT-06, segunda ação): remover membro (admin-only, `swipeActions` na linha
/// + `contextMenu` equivalente para macOS, onde não há swipe) e sair da casa (linha
/// destrutiva no rodapé, qualquer papel). A tela precisou virar um `List` — `.swipeActions`
/// só funciona em linhas de `List`, não em `ScrollView`/`VStack` — mas cada linha continua
/// sendo um `MDCard(.filled)` do Material, com o chrome padrão de lista escondido
/// (`.listRowSeparator`/`.listRowBackground`), para manter a estrutura estabelecida pelos
/// planos 01-07/01-09. Na raiz, a barra superior é a `MDTopAppBar` (a barra do sistema fica
/// escondida só aqui, no iOS).
///
/// Sair da conta (achado A2): linha neutra logo depois de Sair da casa, com o mesmo diálogo da
/// tela sem casa (`signOutConfirmation`); `SessionStore.signOut` encerra a sessão neste
/// aparelho de qualquer jeito, e o servidor só revoga a sessão e para de mandar avisos para ele.
struct HouseholdView: View {
    @Environment(SessionStore.self) private var sessionStore
    @State private var viewModel = HouseholdViewModel()
    @State private var isInviteSheetPresented = false
    @State private var isSignOutConfirmationPresented = false
    @State private var memberPendingRemoval: MemberDTO?
    @State private var isEditNamePresented = false
    @State private var editNameDraft = ""
    /// Há conteúdo da lista por baixo da barra superior (acende a sombra de "rolado").
    @State private var isScrolled = false
    /// Pilha de telas empurradas a partir da Casa (Arquivados e, em DEBUG, o catálogo). Fica em
    /// estado próprio para o toque repetido na aba da Casa poder voltar à raiz.
    @State private var path = NavigationPath()
    /// Contador que o `InHouseholdView` incrementa a cada toque na aba da Casa que já estava
    /// selecionada; cada mudança esvazia `path` (volta à raiz).
    private let reselectCount: Int

    /// O diálogo de saída pergunta se a casa deve ser apagada (a pessoa é a única nela).
    private var isDeletingHousehold: Bool {
        if case .deleteHousehold = viewModel.pendingLeaveConfirmation { return true }
        return false
    }

    /// Título da barra superior da raiz da Casa: o mesmo rótulo da aba.
    static let topBarTitle: String = FMCopy.householdTabLabel

    init(reselectCount: Int = 0) {
        self.reselectCount = reselectCount
    }

    var body: some View {
        // Contêiner de navegação (plano 02-12, `<planner_assumptions>` item 1): a linha
        // "Arquivados" do contrato é uma linha de navegação padrão com chevron, e nenhum
        // contêiner de navegação existia no app — sem ele, a linha não teria para onde
        // empurrar a tela. A barra do sistema da raiz é trocada pela `MDTopAppBar` no iOS; ela
        // volta sozinha nas telas empurradas (Arquivados), com o botão de voltar e o gesto.
        NavigationStack(path: $path) {
            List {
            switch viewModel.state {
            case .loading:
                loadingSkeleton
            case .loaded(let household, let members):
                loadedContent(household: household, members: members)
            case .error(let message, let lastGood):
                errorContent(message: message, lastGood: lastGood)
            }

            if let actionErrorMessage = viewModel.actionErrorMessage {
                Text(actionErrorMessage)
                    .mdTypography(.bodyMedium)
                    .foregroundStyle(.md(.error))
                    .plainRow()
            }

            DeviceThemeRow().plainRow()

            #if DEBUG
            DebugCatalogRow().plainRow()
            #endif

            // "Sair da casa" (01-UI-SPEC.md): linha destrutiva no rodapé, visível para
            // qualquer papel — não depende de `myRole`.
            Button(role: .destructive) {
                viewModel.requestLeave()
            } label: {
                Text(FMCopy.householdLeaveRowLabel)
                    .mdTypography(.labelLarge)
                    .foregroundStyle(.md(.error))
            }
            .plainRow()

            // "Sair da conta" (achado A2): linha neutra, para qualquer papel, logo depois de
            // "Sair da casa". Sem `role: .destructive` — não é apagar nada, é encerrar a
            // sessão neste aparelho.
            Button {
                isSignOutConfirmationPresented = true
            } label: {
                Text(FMCopy.sessionSignOutLabel)
                    .mdTypography(.labelLarge)
                    .foregroundStyle(.md(.primary))
            }
            .plainRow()
            }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .mdBackground()
        .safeAreaInset(edge: .top, spacing: 0) {
            MDTopAppBar(title: Self.topBarTitle, isScrolled: isScrolled)
        }
        .fmTracksTopBarScroll($isScrolled)
        #if os(iOS)
        .toolbarVisibility(.hidden, for: .navigationBar)
        #endif
        .navigationDestination(for: HouseholdRoute.self) { route in
            HouseholdRoute.destination(for: route)
        }
        .onChange(of: reselectCount) {
            path = NavigationPath()
        }
        .task {
            viewModel.sessionStore = sessionStore
            await viewModel.load()
        }
        .sheet(isPresented: $isInviteSheetPresented) {
            InviteSheet()
        }
        .confirmationDialog(
            isDeletingHousehold ? FMCopy.householdDeleteConfirmTitle : FMCopy.householdLeaveRowLabel,
            isPresented: Binding(
                get: { viewModel.pendingLeaveConfirmation != nil },
                set: { isPresented in
                    if !isPresented { viewModel.cancelLeave() }
                }
            ),
            titleVisibility: .visible
        ) {
            // A escolha é capturada ao montar o diálogo, no mesmo molde do de remover membro:
            // fechar o diálogo chama `cancelLeave()` e zera o estado antes de a ação rodar, e o
            // botão confirma exatamente o que a pessoa leu (incluindo o id da casa a apagar).
            if let pending = viewModel.pendingLeaveConfirmation {
                Button(
                    isDeletingHousehold ? FMCopy.householdDeleteConfirmButton : FMCopy.householdLeaveConfirmButton,
                    role: .destructive
                ) {
                    Task { await viewModel.confirmLeave(pending) }
                }
                Button(FMCopy.cancelButtonLabel, role: .cancel) {
                    viewModel.cancelLeave()
                }
            }
        } message: {
            Text(isDeletingHousehold ? FMCopy.householdDeleteConfirmMessage : FMCopy.householdLeaveConfirmMessage)
        }
        .signOutConfirmation(isPresented: $isSignOutConfirmationPresented) {
            Task { await sessionStore.signOut() }
        }
        .confirmationDialog(
            FMCopy.householdRemoveActionLabel,
            isPresented: Binding(
                get: { memberPendingRemoval != nil },
                set: { isPresented in
                    if !isPresented { memberPendingRemoval = nil }
                }
            ),
            titleVisibility: .visible
        ) {
            if let member = memberPendingRemoval {
                Button(FMCopy.householdRemoveConfirmButton, role: .destructive) {
                    let target = member
                    memberPendingRemoval = nil
                    Task { await viewModel.removeMember(target) }
                }
                Button(FMCopy.cancelButtonLabel, role: .cancel) {
                    memberPendingRemoval = nil
                }
            }
        } message: {
            if let member = memberPendingRemoval {
                Text(FMCopy.householdRemoveConfirmMessage(member.displayName ?? FMCopy.householdUnnamedMember))
            }
        }
        // Alert com TextField (iOS 16+/macOS 13+, dentro dos targets de deployment) em vez
        // de uma folha própria — edição de um único campo curto não justifica uma sheet.
        .alert(FMCopy.householdEditNameTitle, isPresented: $isEditNamePresented) {
            TextField(FMCopy.householdEditNameFieldPlaceholder, text: $editNameDraft)
            Button(FMCopy.householdEditNameSaveButton) {
                let draft = editNameDraft
                Task { await viewModel.updateDisplayName(draft) }
            }
            Button(FMCopy.cancelButtonLabel, role: .cancel) {}
        }
        }
    }

    /// Linhas de esqueleto do Material durante a carga inicial (01-UI-SPEC.md
    /// "loading | member-list").
    private var loadingSkeleton: some View {
        ForEach(0..<FMSkeleton.rowCount, id: \.self) { _ in
            FMSkeletonCard(height: FMAppMetrics.memberRowMinHeight)
                .plainRow()
        }
    }

    @ViewBuilder
    private func loadedContent(household: HouseholdDTO, members: [MemberDTO]) -> some View {
        householdHeader(household: household, members: members)
            .plainRow()

        ForEach(members, id: \.id) { member in
            memberRow(member)
                .plainRow()
                .swipeActions(edge: .trailing) {
                    if viewModel.canRemove(member) {
                        removeActionButton(for: member)
                    }
                }
                .contextMenu {
                    if viewModel.canRemove(member) {
                        removeActionButton(for: member)
                    }
                }
        }

        // Linha "Arquivados" (D-15, plano 02-12) — exatamente o mesmo gate visual do botão
        // Convidar acima: esconder é conveniência, a defesa real é o 403 do middleware de
        // papel no servidor para as duas rotas de arquivados (plano 02-11). Não-admin não
        // vê linha nenhuma: nem desabilitada, nem com texto explicativo (convenção de
        // silêncio na ausência).
        if household.myRole == .admin {
            NavigationLink(value: HouseholdRoute.archived) {
                MDListItem(headline: FMCopy.householdArchivedRowLabel) {
                    // O MDListItem junta os filhos num só elemento de acessibilidade; sem esconder
                    // o ícone, o VoiceOver leria o nome do símbolo antes de "Arquivados" (antes,
                    // o `Label` já não anunciava o ícone).
                    Image(systemName: "archivebox")
                        .accessibilityHidden(true)
                }
            }
            .plainRow()
        }
    }

    /// Nome da casa + botão Convidar (admin-only) + contagem/estado de único membro — tudo
    /// junto numa única linha de `List`, já que nenhum destes elementos precisa de
    /// `swipeActions`/`contextMenu` individual.
    @ViewBuilder
    private func householdHeader(household: HouseholdDTO, members: [MemberDTO]) -> some View {
        VStack(alignment: .leading, spacing: MDSpacing.s16) {
            HStack(alignment: .firstTextBaseline) {
                Text(household.name)
                    .mdTypography(.headlineMedium)
                    .foregroundStyle(.md(.onSurface))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer()

                // Conveniência de UI (T-09-02): esconder o botão não é a linha de defesa — o
                // 403 do `RequireRoleMiddleware` no servidor é (plano 01-06). `myRole`
                // sempre vem do que o servidor devolveu, nunca inferido no cliente.
                if household.myRole == .admin {
                    Button {
                        isInviteSheetPresented = true
                    } label: {
                        MDButtonLabel(title: FMCopy.householdInviteCTA, systemImage: "person.badge.plus")
                    }
                    .buttonStyle(.md(.filled))
                }
            }

            // Zero-one-many (01-UI-SPEC.md "zero-one-many | member-list"): singular só com 1
            // membro, plural cobre 2–10 sem mudar de cópia na fronteira de 10.
            Text(members.count == 1 ? FMCopy.householdMemberCountSingular : FMCopy.householdMemberCountPlural(members.count))
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))

            // n=1: cópia no singular em vez de um estado vazio genérico (01-UI-SPEC.md
            // "zero-one-many | member-list") — a casa recém-criada sempre tem o criador como
            // único membro nesta fatia.
            if members.count <= 1 {
                VStack(alignment: .leading, spacing: MDSpacing.s4) {
                    Text(FMCopy.householdSingleMemberHeading)
                        .mdTypography(.titleLarge)
                        .foregroundStyle(.md(.onSurface))
                    Text(FMCopy.householdSingleMemberBody)
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(.md(.onSurfaceVariant))
                }
            }
        }
    }

    /// Avatar de monograma, nome (uma linha, truncado por reticências) e `FMRoleBadge`, com
    /// altura mínima de 56pt (01-UI-SPEC.md § Spacing Scale exceptions). Na própria linha
    /// (`isSelf`), um lápis discreto abre a edição de nome — a Apple só entrega o nome na
    /// primeira autorização, então sem este ponto de edição quem perde esse momento fica
    /// "Sem nome" para sempre (vale também para Google/Microsoft sem nome no perfil).
    private func memberRow(_ member: MemberDTO) -> some View {
        MDCard(.filled) {
            HStack(spacing: MDSpacing.s8) {
                FMMonogramAvatar(initial: FMMonogramAvatar.memberInitial(member.displayName))

                Text(member.displayName ?? FMCopy.householdUnnamedMember)
                    .mdTypography(.bodyLarge)
                    .foregroundStyle(.md(.onSurface))
                    .lineLimit(1)
                    .truncationMode(.tail)

                if member.isSelf {
                    editNameButton(currentName: member.displayName)
                }

                Spacer()

                FMRoleBadge(role: member.role.asHouseholdRole)
            }
            .frame(minHeight: FMAppMetrics.memberRowMinHeight)
        }
    }

    private func editNameButton(currentName: String?) -> some View {
        MDIconButton(systemImage: "pencil", accessibilityLabel: FMCopy.householdEditNameAction) {
            editNameDraft = currentName ?? ""
            isEditNamePresented = true
        }
    }

    /// Compartilhado por `swipeActions` e `contextMenu` — mesma ação, dois pontos de entrada
    /// (01-UI-SPEC.md "the ação de remover aparece por swipeActions ... e também no
    /// contextMenu, para o macOS onde não há swipe").
    private func removeActionButton(for member: MemberDTO) -> some View {
        Button(role: .destructive) {
            memberPendingRemoval = member
        } label: {
            Label(FMCopy.householdRemoveActionLabel, systemImage: "person.badge.minus")
        }
    }

    /// Erro de carga com Tentar de novo inline — preserva a última lista boa (nome +
    /// membros) quando uma já existia, em vez de trocar a tela inteira por um banner de
    /// erro (01-UI-SPEC.md "error | member-list"). A lista de última-boa fica só leitura
    /// (sem swipe/contextMenu — `canRemove(_:)` já devolve falso fora de `.loaded`, dado que
    /// os dados podem estar desatualizados durante o erro).
    @ViewBuilder
    private func errorContent(
        message: String,
        lastGood: (household: HouseholdDTO, members: [MemberDTO])?
    ) -> some View {
        if let lastGood {
            loadedContent(household: lastGood.household, members: lastGood.members)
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
        .plainRow()
    }
}

extension MemberRole {
    /// Ponte para o SF Symbol/rótulo de `FMRoleBadge` (plano 01-03) — `MemberRole` (contrato
    /// de rede) e `FMHouseholdRole` (só apresentação) são tipos deliberadamente separados;
    /// esta é a única tradução entre os dois.
    var asHouseholdRole: FMHouseholdRole {
        switch self {
        case .admin: .admin
        case .adulto: .adult
        case .crianca: .child
        // Papel que esta versão não conhece aparece como "Membro"; a permissão é decidida
        // no servidor.
        case .unknown: .member
        }
    }
}

private extension View {
    /// Esconde o chrome padrão de linha de `List` (separador + fundo) — cada linha desta
    /// tela já traz o próprio fundo (`MDCard`) ou é um bloco de texto solto sobre o
    /// `mdBackground()` da tela inteira.
    func plainRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

#Preview {
    HouseholdView()
        .environment(SessionStore())
}
