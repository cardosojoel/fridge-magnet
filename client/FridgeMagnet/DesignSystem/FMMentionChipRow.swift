import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// Fileira de chips de menção `@Nome` que quebra em várias linhas conforme a largura
/// disponível — usada no compose (menções selecionadas), no cartão do feed, no detalhe e no
/// comentário. Só de leitura: remover uma menção continua sendo pela folha de menção. Quem
/// chama decide se a fileira deve nem renderizar com zero menções.
struct FMMentionChipRow: View {
    let mentions: [MentionDTO]

    /// Texto do chip: `@Nome`, com "Sem nome" quando o servidor não tem o nome da pessoa.
    static func label(for mention: MentionDTO) -> String {
        FMCopy.muralMentionChipLabel(mention.displayName ?? FMCopy.householdUnnamedMember)
    }

    var body: some View {
        MDChipFlow(spacing: MDChipMetrics.spacing) {
            ForEach(mentions, id: \.userID) { mention in
                MDInputChip(Self.label(for: mention))
            }
        }
    }
}
