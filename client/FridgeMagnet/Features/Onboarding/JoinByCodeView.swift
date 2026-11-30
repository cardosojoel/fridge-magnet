import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Ramo "Entrar com código" do gate de casa (D-02, D-05) — os quatro estados exigidos por
/// 01-UI-SPEC.md § UI Considerations `code-entry-form`: vazio/parcial (CTA desabilitado até
/// 6 caracteres), em voo (`ProgressView` + campo desabilitado), código inválido/expirado
/// (estado de erro do campo + tremor, texto preservado) e casa lotada (mensagem verbatim do
/// CONTEXT.md + orientação complementar).
///
/// Nenhum estado é decidido aqui: a view só reflete `JoinByCodeViewModel.submitError`, que
/// por sua vez só traduz o `APIErrorCode` tipado que o servidor devolveu — nunca um
/// `switch` em string de mensagem (T-09-04).
struct JoinByCodeView: View {
    @Environment(SessionStore.self) private var sessionStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var viewModel: JoinByCodeViewModel

    @State private var shakeTicks: CGFloat = 0

    /// Só o código inválido ou expirado faz o campo tremer, e nunca com "Reduzir movimento"
    /// ligado no aparelho. Casa lotada e erro genérico não são erro de digitação.
    static func shouldShake(after error: JoinByCodeViewModel.SubmitError?, reduceMotion: Bool) -> Bool {
        error == .invalidOrExpired && !reduceMotion
    }

    /// A mensagem vira estado de erro do campo só para o código inválido ou expirado; casa
    /// lotada e erro genérico seguem no bloco de erro abaixo do campo.
    static func fieldErrorText(for error: JoinByCodeViewModel.SubmitError?, message: String?) -> String? {
        error == .invalidOrExpired ? message : nil
    }

    var body: some View {
        let fieldError = Self.fieldErrorText(for: viewModel.submitError, message: viewModel.errorMessage)
        MDCard(.outlined) {
            VStack(alignment: .leading, spacing: MDSpacing.s16) {
                MDTextField(
                    text: $viewModel.code,
                    placeholder: "",
                    label: FMCopy.onboardingCodeFieldPlaceholder,
                    errorText: fieldError
                )
                .disabled(viewModel.isSubmitting)
                .modifier(FMShakeEffect(shakes: shakeTicks))
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.characters)
                #endif

                // ProgressView com o campo desabilitado (já acima) durante a validação —
                // 01-UI-SPEC.md "loading | code-entry-form".
                if viewModel.isSubmitting {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else if fieldError == nil, let errorMessage = viewModel.errorMessage {
                    VStack(alignment: .leading, spacing: MDSpacing.s4) {
                        Text(errorMessage)
                            .mdTypography(.bodyMedium)
                            .foregroundStyle(.md(.error))

                        // Orientação complementar da mensagem verbatim de casa lotada —
                        // nunca concatenada na string verbatim em si (CONTEXT.md).
                        if viewModel.submitError == .householdFull {
                            Text(FMCopy.onboardingHouseholdFullErrorDetail)
                                .mdTypography(.bodyMedium)
                                .foregroundStyle(.md(.onSurfaceVariant))
                        }
                    }
                }

                Button(FMCopy.onboardingJoinCTA) {
                    submit()
                }
                .buttonStyle(.md(.filled, fullWidth: true))
                .disabled(!viewModel.canSubmit)
            }
        }
        .onChange(of: viewModel.submitError) { _, newValue in
            guard Self.shouldShake(after: newValue, reduceMotion: reduceMotion) else { return }
            withAnimation(.default) { shakeTicks += 1 }
        }
    }

    /// Sucesso reconfirma o estado no servidor via `SessionStore.hydrate()` — a mesma fonte
    /// de verdade usada por `OnboardingView.submit()` desde o plano 01-07 (T-05-06).
    /// `JoinByCodeViewModel` nunca decide navegação sozinho.
    private func submit() {
        Task {
            await viewModel.submit()
            // Quem já tem casa (o gate pode ter aparecido por falha de rede) volta para ela em
            // vez de ficar preso na mensagem: o servidor já recusou a segunda casa.
            if viewModel.joinedHousehold != nil || viewModel.needsSessionRefresh {
                await sessionStore.hydrate()
            }
        }
    }
}

/// Tremor horizontal do campo em código inválido/expirado (01-UI-SPEC.md "error |
/// code-entry-form"). `GeometryEffect` clássico: `shakes` incrementa a cada erro e SwiftUI
/// interpola `animatableData` sozinho entre o valor antigo e o novo.
private struct FMShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    private let amount: CGFloat = 8
    private let shakesPerUnit: CGFloat = 3

    func effectValue(size: CGSize) -> ProjectionTransform {
        let translation = amount * sin(shakes * .pi * shakesPerUnit)
        return ProjectionTransform(CGAffineTransform(translationX: translation, y: 0))
    }
}

#Preview {
    JoinByCodeView(viewModel: JoinByCodeViewModel())
        .environment(SessionStore())
        .padding()
}
