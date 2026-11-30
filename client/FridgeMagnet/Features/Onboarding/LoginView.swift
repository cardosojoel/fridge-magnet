import AuthenticationServices
import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Tela de login. D-01: a ordem dos três botões é sempre Apple, Google, Microsoft — Apple
/// obrigatório primeiro pela App Store Guideline 4.8, os outros dois na ordem que
/// `01-CONTEXT.md`/`01-UI-SPEC.md` fixam.
///
/// Todo estado por provedor (qual está em andamento, qual mensagem de erro mostrar) vive em
/// `LoginViewModel` — esta view só o reflete. O toque no `SignInWithAppleButton` nativo abre
/// o fluxo `ASAuthorization` real; o toque em Google/Microsoft chama
/// `GoogleSignInService`/`MicrosoftSignInService` (SDKs GIDSignIn/MSAL, plano 01-08). Os três
/// caminhos convergem no mesmo `SessionStore.signIn(provider:identityToken:...)`.
struct LoginView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(SessionStore.self) private var sessionStore

    @State private var viewModel = LoginViewModel()
    // Fluxo Apple dirigido por `ASAuthorizationController` + delegate, não pelo
    // `SignInWithAppleButton` da SwiftUI — o `onCompletion` do wrapper nunca dispara no iOS
    // Simulator mesmo com autorização concluída (ver doc de `AppleSignInCoordinator`).
    @State private var appleCoordinator = AppleSignInCoordinator()

    var body: some View {
        VStack(spacing: MDSpacing.s32) {
            Spacer(minLength: MDSpacing.s64)

            VStack(spacing: MDSpacing.s8) {
                Text(FMCopy.appName)
                    .mdTypography(.displaySmall)
                    .foregroundStyle(.md(.onSurface))
                    .multilineTextAlignment(.center)

                Text(FMCopy.loginTagline)
                    .mdTypography(.bodyLarge)
                    .foregroundStyle(.md(.onSurfaceVariant))
                    .multilineTextAlignment(.center)
            }

            Spacer()

            if let errorMessage = viewModel.errorMessage {
                VStack(spacing: MDSpacing.s8) {
                    Text(errorMessage)
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(.md(.error))
                        .multilineTextAlignment(.center)

                    Button(FMCopy.loginErrorRetry) {
                        viewModel.clearError()
                    }
                    .buttonStyle(.md(.text))
                }
            }

            VStack(spacing: MDSpacing.s8) {
                appleRow
                googleRow
                microsoftRow
            }

            Spacer(minLength: MDSpacing.s32)
        }
        .padding(.horizontal, MDSpacing.s24)
    }

    /// Enquanto `.apple` está em andamento, o controle inteiro troca para `ProgressView` no
    /// mesmo espaço/frame — a estrutura da tela não pode saltar durante o login
    /// (01-UI-SPEC.md "loading | login-buttons"). Os outros dois botões desabilitam, nunca
    /// escondem, via `.disabled(viewModel.isDisabled(.apple))`.
    ///
    /// Botão custom no visual das Apple HIG (fundo preto/branco por esquema, logo +
    /// "Continuar com a Apple"), não o `SignInWithAppleButton` — além do bug de callback do
    /// wrapper (doc de `AppleSignInCoordinator`), o nativo renderizava rótulo em inglês,
    /// inconsistente com os irmãos Google/Microsoft em português.
    @ViewBuilder
    private var appleRow: some View {
        if viewModel.isInProgress(.apple) {
            ProgressView()
                .progressViewStyle(.mdCircular(indicator: .inverseOnSurface))
                .frame(maxWidth: .infinity, minHeight: FMAppMetrics.loginButtonMinHeight)
                .background(colorScheme == .dark ? Color.white : Color.black, in: MDRoundedShape(.medium))
        } else {
            Button {
                // Mesma ordem do fluxo antigo: `beginApple()` roda no toque, antes de o
                // prompt nativo abrir — é o que desabilita os outros dois botões já durante
                // o prompt da Apple.
                viewModel.beginApple()
                Task {
                    let result = await appleCoordinator.signIn()
                    await viewModel.handleAppleCompletion(
                        AppleSignInService.result(from: result),
                        exchange: exchange(provider: .apple)
                    )
                }
            } label: {
                Label(FMCopy.loginContinueWithApple, systemImage: "apple.logo")
                    .mdTypography(.titleMedium)
                    .frame(maxWidth: .infinity, minHeight: FMAppMetrics.loginButtonMinHeight)
            }
            .buttonStyle(.plain)
            .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
            .background(colorScheme == .dark ? Color.white : Color.black, in: MDRoundedShape(.medium))
            .disabled(viewModel.isDisabled(.apple))
        }
    }

    private var googleRow: some View {
        Button {
            Task { await viewModel.signInWithGoogle(exchange: exchange(provider: .google)) }
        } label: {
            Group {
                if viewModel.isInProgress(.google) {
                    ProgressView()
                } else {
                    Text(FMCopy.loginContinueWithGoogle)
                }
            }
            .frame(minHeight: FMAppMetrics.loginButtonMinHeight)
        }
        .buttonStyle(.md(.outlined, fullWidth: true))
        .disabled(viewModel.isInProgress(.google) || viewModel.isDisabled(.google))
    }

    private var microsoftRow: some View {
        Button {
            Task { await viewModel.signInWithMicrosoft(exchange: exchange(provider: .microsoft)) }
        } label: {
            Group {
                if viewModel.isInProgress(.microsoft) {
                    ProgressView()
                } else {
                    Text(FMCopy.loginContinueWithMicrosoft)
                }
            }
            .frame(minHeight: FMAppMetrics.loginButtonMinHeight)
        }
        .buttonStyle(.md(.outlined, fullWidth: true))
        .disabled(viewModel.isInProgress(.microsoft) || viewModel.isDisabled(.microsoft))
    }

    /// `SessionStore` nunca é conhecido por `LoginViewModel` (mantém o modelo testável sem
    /// `FakeTransport`) — esta view é quem fecha o laço, chamando o mesmo
    /// `createSession(provider:identityToken:...)` para os três provedores.
    private func exchange(provider: AuthProvider) -> (String, String?) async throws -> Void {
        { identityToken, displayName in
            try await sessionStore.signIn(provider: provider, identityToken: identityToken, displayName: displayName, gender: nil)
        }
    }
}

#Preview {
    LoginView()
        .environment(SessionStore())
}
