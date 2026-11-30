import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Linha de um comentário em lista plana cronológica (D-08, plano 02-07) — avatar de monograma,
/// nome, texto, horário relativo e as menções do comentário em chips só de leitura. Altura
/// mínima `FMAppMetrics.memberRowMinHeight` — mesma constante já usada pela lista de membros e
/// pelo seletor de menção, para caber avatar + nome + texto sem violar a área de toque mínima
/// da linha.
struct FMCommentRow: View {
    let comment: CommentDTO

    var body: some View {
        HStack(alignment: .top, spacing: MDListItemMetrics.betweenSpace) {
            FMMonogramAvatar(initial: FMMonogramAvatar.commentInitial(comment.authorDisplayName))

            VStack(alignment: .leading, spacing: MDSpacing.s4) {
                HStack(spacing: MDSpacing.s4) {
                    Text(comment.authorDisplayName ?? FMCopy.householdUnnamedMember)
                        .mdTypography(.titleMedium)
                        .foregroundStyle(.md(.onSurface))
                        .lineLimit(1)
                    Text(comment.createdAt, style: .relative)
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(.md(.onSurfaceVariant))
                }

                Text(comment.text)
                    .mdTypography(.bodyLarge)
                    .foregroundStyle(.md(.onSurface))

                if !comment.mentions.isEmpty {
                    FMMentionChipRow(mentions: comment.mentions)
                }
            }
        }
        .frame(minHeight: FMAppMetrics.memberRowMinHeight, alignment: .top)
    }
}
