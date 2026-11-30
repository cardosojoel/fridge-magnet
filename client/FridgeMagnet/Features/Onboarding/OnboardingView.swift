import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Gate obrigatório de casa (D-02) — `RootView` só chega aqui em `.needsHousehold`, e este
/// é o único destino desse estado (não existe navegação imperativa que o contorne).
///
/// O seletor segmentado do 01-UI-SPEC.md tem os dois rótulos desde já: o ramo "Criar casa"
/// (plano 01-07) e o ramo "Entrar com código" (`JoinByCodeView`, plano 01-09) — a segunda
/// pessoa entra na casa por um código de convite ou por um link `fridgemagnet://join/<CODE>`, cujo
/// código guardado em `DeepLinkRouter` é consumido aqui assim que este gate aparece de
/// verdade, nunca antes (D-02).
///
/// Sair da conta (achado A2; decisão do Joel de 29/11/2026): botão de texto neutro abaixo do
/// conteúdo, nos dois modos, com o mesmo diálogo da aba Casa (`signOutConfirmation`).
struct OnboardingView: View {
    private enum Mode: Hashable, Sendable {
        case create
        case join
    }

    @Environment(SessionStore.self) private var sessionStore
    @Environment(DeepLinkRouter.self) private var deepLinkRouter
    @State private var mode: Mode = .create
    @State private var viewModel = OnboardingViewModel()
    @State private var joinViewModel = JoinByCodeViewModel()
    @State private var isSignOutConfirmationPresented = false

    var body: some View {
        VStack(spacing: MDSpacing.s24) {
            MDSegmentedButton(
                selection: $mode,
                segments: [
                    MDSegment(.create, title: FMCopy.onboardingToggleCreate),
                    MDSegment(.join, title: FMCopy.onboardingToggleJoin),
                ],
                accessibilityLabel: FMCopy.onboardingModeAccessibilityLabel
            )

            switch mode {
            case .create:
                createHouseholdForm
            case .join:
                JoinByCodeView(viewModel: joinViewModel)
            }

            Spacer()

            // Fora do `switch`: aparece nos dois modos. Neutro (sem `role: .destructive`):
            // encerra a sessão neste aparelho, não apaga nada.
            Button(FMCopy.sessionSignOutLabel) {
                isSignOutConfirmationPresented = true
            }
            .buttonStyle(.md(.text))
            .disabled(Self.isSignOutDisabled(isCreating: viewModel.isSubmitting, isJoining: joinViewModel.isSubmitting))
        }
        .padding(MDSpacing.s24)
        .task {
            applyPendingDeepLinkIfNeeded()
        }
        .onChange(of: deepLinkRouter.pendingJoinCode) { _, _ in
            applyPendingDeepLinkIfNeeded()
        }
        .signOutConfirmation(isPresented: $isSignOutConfirmationPresented) {
            Task { await sessionStore.signOut() }
        }
    }

    /// "Sair da conta" fica indisponível enquanto a criação da casa ou a entrada com código
    /// estão em andamento — a resposta do servidor chegaria a uma sessão que já saiu.
    static func isSignOutDisabled(isCreating: Bool, isJoining: Bool) -> Bool {
        isCreating || isJoining
    }

    /// Consome um código pendente de `fridgemagnet://join/<CODE>` (D-02): tanto no primeiro
    /// aparecimento deste gate (link aberto antes do login) quanto num link aberto com o
    /// app já rodando neste mesmo gate (`.onChange`, comportamento #6 da Task 1).
    private func applyPendingDeepLinkIfNeeded() {
        guard let code = deepLinkRouter.consumePendingJoinCode() else { return }
        mode = .join
        joinViewModel.prefill(code: code)
    }

    private var createHouseholdForm: some View {
        MDCard(.outlined) {
            VStack(alignment: .leading, spacing: MDSpacing.s16) {
                Text(FMCopy.onboardingCreateHeading)
                    .mdTypography(.titleLarge)
                    .foregroundStyle(.md(.onSurface))

                MDTextField(
                    text: $viewModel.houseName,
                    placeholder: "",
                    label: FMCopy.onboardingHouseNamePlaceholder
                )
                .disabled(viewModel.isSubmitting)

                genderPicker
                    .disabled(viewModel.isSubmitting)

                // ProgressView com os campos desabilitados (não escondidos) durante a
                // criação — 01-UI-SPEC.md "loading | create-house-form".
                if viewModel.isSubmitting {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(.md(.error))
                }

                Button(FMCopy.onboardingCreateCTA) {
                    submit()
                }
                .buttonStyle(.md(.filled, fullWidth: true))
                .disabled(!viewModel.canSubmitCreate)
            }
        }
    }

    private var genderPicker: some View {
        Picker(FMCopy.onboardingGenderLabel, selection: $viewModel.gender) {
            Text(FMCopy.onboardingGenderPlaceholder).tag(Gender?.none)
            Text(FMCopy.onboardingGenderFeminino).tag(Gender?.some(.feminino))
            Text(FMCopy.onboardingGenderMasculino).tag(Gender?.some(.masculino))
            Text(FMCopy.onboardingGenderNaoInformado).tag(Gender?.some(.naoInformado))
        }
        .pickerStyle(.menu)
    }

    /// Cria a casa e, com sucesso, reconfirma o estado no servidor via
    /// `SessionStore.hydrate()` — a mesma fonte de verdade usada por todo o roteador desde
    /// o plano 01-05 (T-05-06). `OnboardingViewModel` nunca decide navegação sozinho.
    private func submit() {
        Task {
            await viewModel.submitCreate()
            // Quem já tem casa (o gate pode ter aparecido por falha de rede) volta para ela em
            // vez de ficar preso na mensagem: o servidor já recusou a segunda casa.
            if viewModel.createdHousehold != nil || viewModel.needsSessionRefresh {
                await sessionStore.hydrate()
            }
        }
    }
}

#Preview {
    OnboardingView()
        .environment(SessionStore())
        .environment(DeepLinkRouter())
}
