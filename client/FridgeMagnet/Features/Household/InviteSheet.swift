import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Folha apresentada pelo botão Convidar da `HouseholdView` (D-05, IDENT-04) — código em
/// destaque na cor primária do Material (01-UI-SPEC.md § Color reserva o acento exatamente
/// para os caracteres do convite), data de expiração e um `ShareLink` com a URL do convite.
///
/// A folha só lista o que `listInvites()` devolveu (rota sob RLS): um convite de outra casa
/// não tem como chegar aqui (IDENT-05, T-09-03). Quem abre este sheet já passou pelo gate
/// `myRole == .admin` de `HouseholdView` — conveniência de UI, não segurança; o 403 do
/// `RequireRoleMiddleware` no servidor é a linha de defesa real (T-09-02).
struct InviteSheet: View {
    @State private var viewModel = InviteSheetViewModel()
    @State private var isReplaceConfirmationPresented = false

    var body: some View {
        VStack(spacing: 0) {
            MDSheetHeader(title: FMCopy.inviteSheetHeading)

            VStack(spacing: MDSpacing.s24) {
                switch viewModel.state {
                case .loading:
                    ProgressView()
                case .loaded(let invite):
                    inviteContent(invite)
                case .error(let message):
                    errorContent(message: message)
                }
            }
            .padding(.horizontal, MDSpacing.s24)
            .padding(.bottom, MDSpacing.s24)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mdSheetStyle()
        .presentationDetents([.medium])
        .task {
            await viewModel.loadOrCreateInvite()
        }
    }

    private func inviteContent(_ invite: InviteDTO) -> some View {
        VStack(spacing: MDSpacing.s16) {
            // Único uso da cor de destaque fora de CTA (01-UI-SPEC.md § Color): "the invite-code
            // characters themselves (emphasis text)".
            Text(invite.code)
                .mdTypography(.displaySmall)
                .foregroundStyle(.md(.primary))
                .tracking(4)

            Text(FMCopy.inviteSheetExpiresLabel(invite.expiresAt))
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))

            if let url = URL(string: invite.url) {
                ShareLink(item: url) {
                    MDButtonLabel(title: FMCopy.inviteSheetShareCTA, systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.md(.filled, fullWidth: true))
            }

            // Revogar derruba também o código que outro admin acabou de mandar, então o toque
            // só abre o diálogo; a revogação é do servidor, só admin (decisão do Joel de
            // 29/11/2026, item 7).
            Button {
                isReplaceConfirmationPresented = true
            } label: {
                MDButtonLabel(title: FMCopy.inviteSheetReplaceCTA)
            }
            .buttonStyle(.md(.text, fullWidth: true))
            .confirmationDialog(
                FMCopy.inviteSheetReplaceCTA,
                isPresented: $isReplaceConfirmationPresented,
                titleVisibility: .visible
            ) {
                Button(FMCopy.inviteSheetReplaceCTA, role: .destructive) {
                    Task { await viewModel.replaceInvite() }
                }
                Button(FMCopy.cancelButtonLabel, role: .cancel) {}
            } message: {
                Text(FMCopy.inviteSheetReplaceFootnote)
            }

            Text(FMCopy.inviteSheetReplaceFootnote)
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))
        }
        .frame(maxWidth: .infinity)
    }

    private func errorContent(message: String) -> some View {
        VStack(spacing: MDSpacing.s8) {
            Text(message)
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.error))

            Button(FMCopy.retryButtonLabel) {
                Task { await viewModel.loadOrCreateInvite() }
            }
            .buttonStyle(.md(.text))
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    InviteSheet()
}
