import FridgeMagnetShared
import MaterialDesign
import SwiftUI

/// `PhotoDownloadDTO` já carrega `id: UUID` (a própria foto) — conformidade aditiva, só do
/// lado do cliente, para o carrossel de foto do design system consumir a lista de URLs
/// diretamente, sem um tipo de wrapper. Nenhum campo novo, nenhuma mudança de comportamento.
extension PhotoDownloadDTO: Identifiable {}

/// `RecadoDTO` já carrega `id: UUID` — conformidade aditiva, só do lado do cliente, para
/// `MuralFeedView` apresentar `RecadoDetailView` com `.sheet(item:)` (plano 02-07 Task 3) em
/// vez de um par `Bool`+recado guardado à parte. Nenhum campo novo, nenhuma mudança de
/// comportamento.
extension RecadoDTO: Identifiable {}

/// Um recado do feed, envolto em `MDCard` (01-UI-SPEC.md § Native Materials).
///
/// Composição completa (planos 02-05/02-06/02-07/02-12), nesta ordem — a ordem é contrato do
/// `02-UI-SPEC.md` § Native Materials, não preferência: selo de fixado (quando fixado, D-14),
/// nome do autor + horário relativo, carrossel de fotos (quando há foto), texto com truncagem
/// em ~5 linhas e "ver mais" inline, chips de menção (quando há menção), barra de reação de
/// conjunto fechado (D-07/D-07b), botão Comentar (sempre, A14), e prévia dos 2 últimos
/// comentários com link para o detalhe a partir de 3. O menu de overflow `ellipsis` é mostrado
/// quando há algum item para exibir: o recado é meu (Editar/Apagar, D-03) **ou** algum sinal de
/// permissão calculado no servidor (`canPin`/`canArchive`, D-14/D-15) está verdadeiro — o cliente
/// nunca decide isso comparando papel/nome/posição. Os diálogos de confirmação de apagar e de
/// arquivar moram aqui (não no chamador): `onDelete`/`onArchive` só são invocados depois que a
/// pessoa confirma.
struct RecadoCard: View {
    let recado: RecadoDTO
    /// URLs de leitura das fotos deste recado — passadas pela view pai
    /// (`MuralFeedViewModel.photoURLs(for:)`, plano 02-06 Task 3), porque `RecadoCard` não
    /// tem acesso direto ao view model do feed.
    var photoURLs: [PhotoDownloadDTO] = []
    var onEdit: (RecadoDTO) -> Void
    var onDelete: (RecadoDTO) -> Void
    /// Toque num emoji da barra — o chamador (`MuralFeedView`) liga isto a
    /// `viewModel.toggleReaction(recadoID:kind:)`; o cartão em si não fala com a rede.
    var onReact: (ReactionKind) -> Void
    /// Fixar este recado (D-14, plano 02-12) — só chamado quando `recado.canPin` deixou o
    /// item aparecer; a decisão real é do servidor, a cada requisição.
    var onPin: (RecadoDTO) -> Void
    /// Desafixar este recado (D-14) — mesmo contrato de `onPin`.
    var onUnpin: (RecadoDTO) -> Void
    /// Arquivar este recado (D-15) — só invocado DEPOIS da confirmação no diálogo próprio
    /// (estilo padrão, não destrutivo).
    var onArchive: (RecadoDTO) -> Void
    /// Mensagem inline de uma ação que falhou neste recado especificamente — `nil` na maior
    /// parte do tempo; `MuralFeedView` só preenche quando
    /// `viewModel.actionErrorRecadoID == recado.id`, pra uma falha num cartão não aparecer
    /// pendurada embaixo de todos os outros cartões da lista. Nome neutro de propósito
    /// (plano 02-12): o mesmo espaço abaixo da barra recebe tanto o erro de reação quanto o
    /// erro de ação de menu (fixar/desafixar/arquivar) — um nome que dissesse "reação"
    /// mentiria.
    var inlineErrorMessage: String? = nil
    /// Abre `RecadoDetailView` deste recado — aberto pelo botão Comentar, sempre visível (A14),
    /// e pela prévia de comentários.
    var onOpenDetail: () -> Void

    @State private var isTextExpanded = false
    @State private var isDeleteConfirmationPresented = false
    @State private var isArchiveConfirmationPresented = false

    /// Variante do cartão do recado: preenchido, opaco, sem sombra.
    static let cardVariant: MDCardVariant = .filled
    /// Quanto a foto sangra para fora do conteúdo até a borda do cartão: o recuo interno do
    /// próprio cartão, para a imagem tocar a borda em cima e nas laterais.
    static let photoBleed: CGFloat = MDCardMetrics.padding

    var body: some View {
        MDCard(Self.cardVariant) {
            VStack(alignment: .leading, spacing: MDSpacing.s8) {
                // Selo de fixado acima do cabeçalho do autor (D-14) — só quando o instante
                // de fixação existe; sem fixação, nada é desenhado (convenção de silêncio
                // na ausência, mesma das fotos e das menções).
                if recado.pinnedAt != nil {
                    FMPinnedBadge()
                }

                header

                if !recado.photos.isEmpty {
                    photoCarousel
                }

                if let text = recado.text, !text.isEmpty {
                    recadoText(text)
                }

                if !recado.mentions.isEmpty {
                    FMMentionChipRow(mentions: recado.mentions)
                }

                eventSection

                locationSection

                reactionSection
                    .padding(.top, MDSpacing.s16)

                commentButton
                if Self.commentAffordances(commentCount: recado.commentCount).showsPreview {
                    commentSummarySection
                        .padding(.top, MDSpacing.s8)
                }
            }
        }
        .confirmationDialog(
            FMCopy.muralRecadoDeleteAction,
            isPresented: $isDeleteConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button(FMCopy.muralRecadoDeleteConfirmButton, role: .destructive) {
                onDelete(recado)
            }
            Button(FMCopy.cancelButtonLabel, role: .cancel) {}
        } message: {
            Text(FMCopy.muralRecadoDeleteConfirmMessage)
        }
        .confirmationDialog(
            FMCopy.muralRecadoArchiveAction,
            isPresented: $isArchiveConfirmationPresented,
            titleVisibility: .visible
        ) {
            // Deliberadamente SEM papel destrutivo no botão de confirmar (diferença única
            // em relação ao diálogo de apagar acima): arquivar é recuperável (pelo admin),
            // apagar não é — usar o mesmo vermelho para os dois apagaria a distinção
            // justamente no momento em que ela importa (02-UI-SPEC.md § Addendum 2, D-15).
            Button(FMCopy.muralRecadoArchiveConfirmButton) {
                onArchive(recado)
            }
            Button(FMCopy.cancelButtonLabel, role: .cancel) {}
        } message: {
            Text(FMCopy.muralRecadoArchiveConfirmMessage)
        }
    }

    /// Linha de evento do lembrete (D-16, plano 02-15) — espelho declarado da seção de
    /// localização logo abaixo: glifo de sino preenchido em tom **secundário** — e nunca
    /// o token de destaque, porque um lembrete publicado não é mais uma seleção ativa,
    /// exatamente o precedente do pino de localização publicada — mais o texto no papel
    /// de rótulo, em tom secundário, quebrando em até duas linhas. Nada é desenhado
    /// quando o par não vem (ausência é silêncio, como foto/menção/localização). Tocar a
    /// linha não faz nada, por decisão — é conteúdo, não controle. A ordem completa do
    /// corpo passa a ser: selo de fixado, cabeçalho, fotos, texto, menções, **evento**,
    /// localização, reações, comentários (§ Native Materials + Supersessões do Adendo 3).
    @ViewBuilder
    private var eventSection: some View {
        if let eventAt = recado.eventAt,
           let offsetSeconds = recado.remindOffsetSeconds,
           let offset = ReminderOffset(rawValue: offsetSeconds) {
            HStack(alignment: .firstTextBaseline, spacing: MDSpacing.s4) {
                Image(systemName: "bell.fill")
                Text(FMCopy.muralRecadoEventRow(eventAt: eventAt, offset: offset))
                    .lineLimit(2)
            }
            .mdTypography(.bodyMedium)
            .foregroundStyle(.md(.onSurfaceVariant))
        }
    }

    /// Localização do recado publicado (D-12, plano 02-10) — exatamente dois elementos,
    /// nesta ordem: linha de pino em círculo + texto guardado (ambos em `onSurfaceVariant`, cor
    /// neutra e nunca destaque — numa publicação a localização já não é uma seleção ativa,
    /// §Color do 02-UI-SPEC.md), e o trecho de mapa logo abaixo. O texto guardado é a
    /// própria cópia, sem invólucro, quebrando em até duas linhas antes de truncar. Sem
    /// localização, nada é desenhado — ausência é silêncio, como já é para foto e menção.
    /// Nenhum caminho de toque para o app de mapas: contexto decorativo por decisão.
    @ViewBuilder
    private var locationSection: some View {
        if let location = recado.location {
            VStack(alignment: .leading, spacing: MDSpacing.s4) {
                HStack(alignment: .firstTextBaseline, spacing: MDSpacing.s4) {
                    Image(systemName: "mappin.circle.fill")
                    Text(location.text)
                        .lineLimit(2)
                }
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))

                FMLocationPreview(lat: location.lat, lng: location.lng)
            }
        }
    }

    /// Barra de reação completa + mensagem de erro inline quando a reação deste cartão
    /// específico falhou — nunca navega, nunca esvazia a lista (mesmo comportamento do
    /// detalhe).
    private var reactionSection: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s4) {
            FMReactionBar(reactions: recado.reactions, myReaction: recado.myReaction, onTap: onReact)

            if let inlineErrorMessage {
                Text(inlineErrorMessage)
                    .mdTypography(.bodyMedium)
                    .foregroundStyle(.md(.error))
            }
        }
    }

    /// O que o cartão mostra sobre comentários e depende da contagem (A14), como regra pura e
    /// testável. O botão "Comentar" não entra aqui: é desenhado sempre, porque é o único
    /// caminho para o primeiro comentário, e a prévia só existe quando já há comentário.
    struct CommentAffordances: Equatable {
        /// Prévia dos dois comentários mais recentes; o toque nela também abre o detalhe.
        let showsPreview: Bool
        /// Link "Ver todos os N comentários", a partir de 3.
        let showsCountLink: Bool
    }

    static func commentAffordances(commentCount: Int) -> CommentAffordances {
        CommentAffordances(showsPreview: commentCount > 0, showsCountLink: commentCount >= 3)
    }

    /// Botão de texto sempre visível (A14), entre a barra de reações e a prévia: abre o
    /// detalhe, onde se lê e se escreve comentário. Estilo explícito porque o cartão é linha
    /// de `List` — com o estilo automático, um toque em qualquer ponto da linha dispararia a
    /// ação. O texto visível é o rótulo do leitor de tela; o ícone fica oculto para ele.
    private var commentButton: some View {
        Button {
            onOpenDetail()
        } label: {
            MDButtonLabel(title: FMCopy.muralRecadoCommentAction, systemImage: "bubble.right")
        }
        .buttonStyle(.md(.text))
        .mdTouchTarget()
        .accessibilityHint(FMCopy.muralRecadoCommentAccessibilityHint)
    }

    /// De 1 a 2 comentários: só a prévia. A partir de 3: prévia dos 2 mais recentes + o link
    /// de contagem — as duas condições vêm de `commentAffordances(commentCount:)`. Tocar em
    /// qualquer área do resumo abre o detalhe. Só é desenhada quando há comentário (ver
    /// `body`); com zero, o caminho é o botão "Comentar".
    private var commentSummarySection: some View {
        Button {
            onOpenDetail()
        } label: {
            VStack(alignment: .leading, spacing: MDSpacing.s4) {
                ForEach(recado.latestComments.prefix(2), id: \.id) { comment in
                    FMCommentRow(comment: comment)
                }

                if Self.commentAffordances(commentCount: recado.commentCount).showsCountLink {
                    HStack(spacing: MDSpacing.s4) {
                        Image(systemName: "bubble.right")
                        Text(FMCopy.muralFeedCommentCountLink(recado.commentCount))
                    }
                    .mdTypography(.bodyMedium)
                    .foregroundStyle(.md(.primary))
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// Carrossel de foto, borda a borda dentro do `MDCard` — cantos superiores herdam o raio
    /// do cartão (`MDCardMetrics.corner`), inferiores retos onde o texto continua abaixo
    /// (02-UI-SPEC.md § Native Materials). Compensa o recuo interno do `MDCard` com padding
    /// negativo (`photoBleed`) nos três lados que tocam a borda superior/laterais, para a
    /// imagem chegar até a borda do cartão. `AsyncImage` com `FMPhotoPlaceholder` enquanto carrega — uma
    /// única foto não mostra pontos de página (o carrossel só desenha o indicador com 2+
    /// itens).
    /// Data de captura por id de foto (D-11, plano 02-09): o carrossel renderiza a lista de
    /// URLs assinadas (`photoURLs`), que não carrega metadado — `recado.photos` carrega o
    /// `capturedAt` resolvido pelo servidor (plano 02-08), e as duas listas compartilham o
    /// mesmo id de foto. Foto sem entrada no mapa (só um feed inconsistente produziria)
    /// simplesmente não recebe legenda.
    private var capturedAtByPhotoID: [UUID: Date] {
        Dictionary(uniqueKeysWithValues: recado.photos.map { ($0.id, $0.capturedAt) })
    }

    private var photoCarousel: some View {
        FMPhotoCarousel(items: photoURLs) { photo in
            AsyncImage(url: photo.downloadURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .empty:
                    FMPhotoPlaceholder()
                case .failure:
                    Color.clear
                @unknown default:
                    Color.clear
                }
            }
            .clipped()
            // Canto inferior ESQUERDO com recuo de MDSpacing.s8 — o centro inferior é dos
            // pontos de página do carrossel; o componente decide sozinho se aparece (só
            // quando o dia de captura difere do dia do post, D-11).
            .overlay(alignment: .bottomLeading) {
                if let capturedAt = capturedAtByPhotoID[photo.id] {
                    FMPhotoDateBadge(capturedAt: capturedAt, postedAt: recado.createdAt)
                        .padding(MDSpacing.s8)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(MDRoundedShape(MDCardMetrics.corner, edges: .top))
        .padding(.top, -Self.photoBleed)
        .padding(.horizontal, -Self.photoBleed)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(recado.authorDisplayName ?? FMCopy.householdUnnamedMember)
                .mdTypography(.titleMedium)
                .foregroundStyle(.md(.onSurface))
                .lineLimit(1)

            Text(recado.createdAt, style: .relative)
                .mdTypography(.bodyMedium)
                .foregroundStyle(.md(.onSurfaceVariant))

            Spacer()

            // D-14 amplia a condição de D-03: o menu renderiza quando há ALGUM item para
            // mostrar — o recado é meu (Editar/Apagar) ou algum dos dois sinais de
            // permissão do DTO está verdadeiro (fixar/arquivar). Todos os três sinais são
            // calculados no servidor; nenhuma comparação de papel de membro existe neste
            // arquivo, por desenho (zero-trust) — esconder itens é conveniência, a defesa
            // real é a checagem do handler a cada requisição.
            if recado.isMine || recado.canPin || recado.canArchive {
                overflowMenu
            }
        }
    }

    private var overflowMenu: some View {
        Menu {
            // D-03 intacto: Editar continua condicionado à autoria — a ampliação de
            // D-14/D-15 dá ao admin curadoria (fixar/arquivar), nunca edição.
            if recado.isMine {
                Button {
                    onEdit(recado)
                } label: {
                    Label(FMCopy.muralRecadoEditAction, systemImage: "pencil")
                }
            }
            // D-14: item de fixar/desafixar quando o sinal do servidor permite, alternando
            // cópia e glifo conforme o recado já esteja fixado.
            if recado.canPin {
                if recado.pinnedAt == nil {
                    Button {
                        onPin(recado)
                    } label: {
                        Label(FMCopy.muralRecadoPinAction, systemImage: "pin")
                    }
                } else {
                    Button {
                        onUnpin(recado)
                    } label: {
                        Label(FMCopy.muralRecadoUnpinAction, systemImage: "pin.slash")
                    }
                }
            }
            // D-15: arquivar abre o diálogo de confirmação em vez de agir na hora — o
            // diálogo é a rede de segurança de uma ação que só o admin desfaz.
            if recado.canArchive {
                Button {
                    isArchiveConfirmationPresented = true
                } label: {
                    Label(FMCopy.muralRecadoArchiveAction, systemImage: "archivebox")
                }
            }
            // D-03 intacto: Apagar continua só do autor, e o item destrutivo é o último.
            if recado.isMine {
                Button(role: .destructive) {
                    isDeleteConfirmationPresented = true
                } label: {
                    Label(FMCopy.muralRecadoDeleteAction, systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(.md(.onSurfaceVariant))
                .frame(width: MDIconButtonMetrics.containerSize, height: MDIconButtonMetrics.containerSize)
                .mdTouchTarget()
        }
    }

    private func recadoText(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: MDSpacing.s4) {
            Text(text)
                .mdTypography(.bodyLarge)
                .foregroundStyle(.md(.onSurface))
                .lineLimit(isTextExpanded ? nil : 5)

            if !isTextExpanded, isLikelyTruncated(text) {
                Button(FMCopy.muralRecadoExpandText) {
                    isTextExpanded = true
                }
                .buttonStyle(.md(.text))
            }
        }
    }

    /// Heurística de "provavelmente passa de ~5 linhas" — sem medir layout de verdade
    /// (backstop, 02-UI-SPEC.md "long-text | feed (recado text)": "verificado visualmente,
    /// sem teste explícito de contagem de linha definido"). ~40 caracteres por linha é uma
    /// aproximação razoável para `bodyLarge` em largura de tela de telefone.
    private func isLikelyTruncated(_ text: String) -> Bool {
        let approxCharsPerLine = 40
        let lineBreaks = text.filter { $0 == "\n" }.count
        return text.count > approxCharsPerLine * 5 || lineBreaks >= 5
    }
}
