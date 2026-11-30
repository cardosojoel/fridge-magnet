import MaterialDesign
import SwiftUI

/// Linha de compose da localização escolhida (D-12, plano 02-10) — campo de texto do Material
/// com pino à esquerda (seleção confirmada em tempo de compose, mesmo papel do chip de menção),
/// editável e pré-preenchido com o nome do lugar escolhido, e botão de limpar à direita em
/// tratamento neutro: é edição desfazível antes de postar, não remoção de dado real, então o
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

/// Linha de compose do lembrete escolhido (D-16, plano 02-15) — espelho de `FMLocationField`,
/// com DUAS diferenças de contrato: o texto é um RESUMO derivado do par (data/hora +
/// antecedência), não editável, e o toque no resumo REABRE a folha de configuração
/// pré-preenchida. Por isso não é um `MDTextField`: o resumo é um botão com a cara de campo
/// filled (sino em `primary`, texto em uma linha, mesmas medidas e fundo do campo), e o botão
/// de limpar fica dentro do campo, à direita, neutro e com o rótulo da tabela de cópia.
struct FMReminderField: View {
    let summary: String
    let onTapSummary: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: MDTextFieldMetrics.iconTextSpace) {
            Button(action: onTapSummary) {
                HStack(spacing: MDTextFieldMetrics.iconTextSpace) {
                    Image(systemName: "bell.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: MDTextFieldMetrics.iconSize, height: MDTextFieldMetrics.iconSize)
                        .foregroundStyle(.md(.primary))
                        .accessibilityHidden(true)

                    Text(summary)
                        .mdTypography(.bodyLarge)
                        .foregroundStyle(.md(.onSurface))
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
                .fill(MDRoleStyle(.surfaceContainerHighest))
        )
    }
}
