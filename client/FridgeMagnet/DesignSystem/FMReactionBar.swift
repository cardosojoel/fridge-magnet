import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Barra de reações de conjunto fechado (D-07/D-07b, plano 02-07) — deriva os botões de
/// `ReactionKind.knownCases`, nunca uma lista escrita à mão, para acrescentar um
/// emoji no futuro ser uma edição do enum e não da view. Reação que o servidor ganhou depois
/// desta versão do app chega como `.unknown` (A18): não vira botão, não aparece no resumo e não
/// entra na soma. Cada reação é um `MDIconButton` de alternância: desligado é padrão (sem
/// contêiner), ligado é tonal, de modo que a escolha de quem está vendo aparece na forma (o
/// contêiner), não só na cor, e o estilo acrescenta o traço de selecionado para o leitor de
/// tela. O rótulo lido em voz alta vem de `FMCopy` (o glifo de
/// emoji sozinho não diz qual é a reação). A linha de resumo abaixo só é renderizada quando a
/// soma das contagens das reações conhecidas é > 0; numeral simples, sem ramificação de
/// singular/plural.
struct FMReactionBar: View {
    let reactions: [ReactionCountDTO]
    let myReaction: ReactionKind?
    let onTap: (ReactionKind) -> Void

    /// Entradas da linha de resumo: contagem maior que zero e tipo que esta versão conhece
    /// (A18). Reação nova do servidor não aparece nem soma, e nunca repete o `id` do `ForEach`.
    static func visibleSummaryEntries(_ reactions: [ReactionCountDTO]) -> [ReactionCountDTO] {
        reactions.filter { $0.count > 0 && $0.kind != .unknown }
    }

    /// Variante e estado de alternância do botão de uma reação: desligado `.standard` (sem
    /// contêiner), ligado `.tonal` (contêiner de cor própria).
    static func buttonAppearance(isSelected: Bool) -> (variant: MDIconButtonVariant, isSelected: Bool) {
        isSelected ? (.tonal, true) : (.standard, false)
    }

    /// Largura mínima da fileira: todas as reações lado a lado, cada uma com a área de toque
    /// mínima da plataforma.
    static func minimumWidth(for platform: MDPlatform) -> CGFloat {
        CGFloat(ReactionKind.knownCases.count) * MDTouchTarget.minimum(for: platform)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s8) {
            HStack(spacing: 0) {
                ForEach(ReactionKind.knownCases, id: \.self) { kind in
                    reactionButton(kind)
                }
            }

            if totalCount > 0 {
                summaryRow
            }
        }
    }

    private func reactionButton(_ kind: ReactionKind) -> some View {
        let appearance = Self.buttonAppearance(isSelected: myReaction == kind)
        return MDIconButton(
            accessibilityLabel: FMCopy.muralReactionAccessibilityLabel(kind),
            variant: appearance.variant,
            isSelected: appearance.isSelected,
            action: { onTap(kind) },
            icon: { Text(kind.glyph).mdTypography(.titleLarge) }
        )
    }

    private var totalCount: Int {
        Self.visibleSummaryEntries(reactions).reduce(0) { $0 + $1.count }
    }

    /// Cada emoji presente (contagem > 0) com o numeral ao lado, destaque `primary` no do
    /// próprio requisitante.
    private var summaryRow: some View {
        HStack(spacing: MDSpacing.s8) {
            ForEach(Self.visibleSummaryEntries(reactions), id: \.kind) { entry in
                HStack(spacing: MDSpacing.s4) {
                    Text(entry.kind.glyph)
                        .mdTypography(.bodyLarge)
                    Text(String(entry.count))
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(entry.kind == myReaction ? .md(.primary) : .md(.onSurfaceVariant))
                }
            }
        }
    }
}
