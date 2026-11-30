import MaterialDesign
import SwiftUI

/// Linha de compose da localização escolhida (D-12, plano 02-10) — campo de texto do Material
/// com pino à esquerda (o ícone de campo do pacote, em `onSurfaceVariant`, sem papel de
/// destaque), editável e pré-preenchido com o nome do lugar escolhido, e botão de limpar à
/// direita em tratamento neutro: é edição desfazível antes de postar, não remoção de dado real, então o
/// papel de erro nunca entra neste componente. O fechamento de texto é isolado no `MainActor`,
/// onde o view-model vive.
struct FMLocationField: View {
    let text: String
    let onTextChange: @MainActor (String) -> Void
    let onClear: () -> Void

    var body: some View {
        MDTextField(
            text: Binding(get: { text }, set: { onTextChange($0) }),
            placeholder: FMCopy.muralComposeLocationPlaceholder,
            leadingSystemImage: "mappin.circle.fill"
        ) {
            MDIconButton(
                systemImage: "xmark.circle.fill",
                accessibilityLabel: FMCopy.muralComposeRemoveLocationAccessibilityLabel,
                action: onClear
            )
        }
    }
}

/// Linha de compose do lembrete escolhido (D-16, plano 02-15) — vizinha de `FMLocationField`
/// na mesma coluna, mas desenhada à mão, com DUAS diferenças de contrato: o texto é um RESUMO
/// derivado do par (data/hora + antecedência), não editável, e o toque no resumo REABRE a folha
/// de configuração pré-preenchida. Por isso não é um `MDTextField`: o resumo é um botão com a
/// cara de campo filled (sino em `primary`, texto em uma linha, mesmas medidas e fundo do campo),
/// e o botão de limpar fica dentro do campo, à direita, neutro e com o rótulo da tabela de cópia.
/// Desabilitado, usa os papéis esmaecidos do campo desabilitado do pacote.
struct FMReminderField: View {
    let summary: String
    let onTapSummary: () -> Void
    let onClear: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .body) private var bellSize = MDTextFieldMetrics.iconSize

    /// Papéis do campo, habilitado ou não: o desabilitado repete o do `MDTextField` (texto e ícone
    /// a 38% de `onSurface`, fundo a 4%).
    struct Roles: Equatable {
        let icon: MDRoleStyle
        let text: MDRoleStyle
        let container: MDRoleStyle
    }

    static func roles(isEnabled: Bool) -> Roles {
        guard isEnabled else {
            let faded = MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.content)
            return Roles(
                icon: faded,
                text: faded,
                container: MDRoleStyle(.onSurface, opacity: MDDisabledOpacity.filledFieldContainer)
            )
        }
        return Roles(
            icon: MDRoleStyle(.primary),
            text: MDRoleStyle(.onSurface),
            container: MDRoleStyle(.surfaceContainerHighest)
        )
    }

    var body: some View {
        let roles = Self.roles(isEnabled: isEnabled)
        return HStack(spacing: MDTextFieldMetrics.iconTextSpace) {
            Button(action: onTapSummary) {
                HStack(spacing: MDTextFieldMetrics.iconTextSpace) {
                    Image(systemName: "bell.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: bellSize, height: bellSize)
                        .foregroundStyle(roles.icon)
                        .accessibilityHidden(true)

                    Text(summary)
                        .mdTypography(.bodyLarge)
                        .foregroundStyle(roles.text)
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }
                .frame(minHeight: MDTextFieldMetrics.minHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            MDIconButton(
                systemImage: "xmark.circle.fill",
                accessibilityLabel: FMCopy.muralComposeRemoveReminderAccessibilityLabel,
                action: onClear
            )
        }
        .padding(.leading, MDTextFieldMetrics.horizontalPadding)
        .padding(.trailing, MDTextFieldMetrics.iconSidePadding)
        .background(
            MDRoundedShape(MDTextFieldMetrics.corner, edges: .top)
                .fill(roles.container)
        )
    }
}
