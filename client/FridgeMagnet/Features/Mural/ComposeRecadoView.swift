import FridgeMagnetShared
import MaterialDesign
import PhotosUI
import SwiftUI

#if canImport(ImageIO)
import ImageIO
import UniformTypeIdentifiers
#endif

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Tela cheia de compose estilo Instagram (D-13, plano 02-13) — apresentada por
/// `MuralFeedView` a partir do FAB (modo novo) ou do item "Editar" do menu de overflow de
/// `RecadoCard` (modo edição): `fullScreenCover` no iOS, folha grande de dimensões mínimas
/// declaradas no macOS (onde `fullScreenCover` não existe no framework).
///
/// Fundo de tela do app (superfície do Material, o mesmo fundo do feed), nunca estilo de
/// folha — a Supersessão item 1 do Addendum 2 do `02-UI-SPEC.md` aposentou o fundo de folha
/// + arredondamento da versão compacta. A tela inteira rola como uma coisa só; as folhas
/// aninhadas (seletor de menção) mantêm o estilo de folha que já tinham. Seleção de fotos via `PhotosPicker`
/// (framework `PhotosUI` nativo — **não** exige `NSPhotoLibraryUsageDescription` porque o
/// seletor roda fora do processo do app), com contador/teto/estado por foto (plano 02-06).
struct ComposeRecadoView: View {
    @State private var viewModel: ComposeRecadoViewModel
    @State private var photoPickerSelection: [PhotosPickerItem] = []
    @State private var isMentionPickerPresented = false
    @State private var isLocationSearchPresented = false
    @State private var isReminderConfigPresented = false
    /// Se há conteúdo rolado por baixo da barra superior (a sombra da barra só acende então).
    @State private var isScrolled = false
    @Environment(\.dismiss) private var dismiss

    /// Como a foto em preparo é coberta conforme o estado de envio: `pending` e `uploading`
    /// escurecem e mostram progresso (as três etapas de envio — presign, PUT, confirm — nunca
    /// deixam a pessoa sem sinal); `failed` mostra o aviso com retentativa; `uploaded` não
    /// cobre nada.
    enum StagedPhotoOverlay: Equatable {
        case none
        case progress
        case failed
    }

    static func stagedPhotoOverlay(for state: ComposeRecadoViewModel.StagedPhoto.UploadState) -> StagedPhotoOverlay {
        switch state {
        case .pending, .uploading: .progress
        case .failed: .failed
        case .uploaded: .none
        }
    }

    /// Chamado uma vez, com o `RecadoDTO`, quando o recado é criado ou salvo — quem apresenta
    /// a tela decide o que fazer (inserir no topo do feed, recarregar). Reenviar fotos depois
    /// não o chama de novo, para o feed não ganhar o mesmo cartão duas vezes. A tela fecha só
    /// quando o view model chama `closeCompose` (resultado `.published`); uma falha parcial
    /// de envio de foto mantém a tela aberta, com a foto afetada e a retentativa visíveis
    /// (D-01, A12, A13).
    let onSuccess: (RecadoDTO) -> Void

    init(
        mode: ComposeRecadoViewModel.Mode,
        initialText: String = "",
        initialLocation: RecadoLocationDTO? = nil,
        initialReminder: ComposeRecadoViewModel.SelectedReminder? = nil,
        initialMentions: [MentionDTO] = [],
        onSuccess: @escaping (RecadoDTO) -> Void
    ) {
        _viewModel = State(initialValue: ComposeRecadoViewModel(
            mode: mode, initialText: initialText, initialLocation: initialLocation,
            initialReminder: initialReminder, initialMentions: initialMentions
        ))
        self.onSuccess = onSuccess
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar

            // A tela inteira rola como uma coisa só — nenhum elemento interno tem rolagem
            // própria (02-UI-SPEC.md § Addendum 2, Supersessão item 3). Enquanto o envio está
            // em voo, o formulário inteiro desabilita; o sinal de progresso mora na posição de
            // enviar da barra superior.
            ScrollView {
                VStack(alignment: .leading, spacing: MDSpacing.s24) {
                    photoSection

                    // Sem nenhum modificador de limite de linhas — nem mínimo, nem máximo: o
                    // campo cresce com o texto e quem rola é a tela (D-13; a remoção do antigo
                    // teto de ~10 linhas é a Supersessão item 3, a causa literal do "muito
                    // travada" do dogfooding).
                    // Depois de publicar, o texto e as opções travam: o botão passa a só
                    // enviar fotos, e uma mudança aqui se perderia em silêncio (A13).
                    MDTextField(text: $viewModel.text, placeholder: FMCopy.muralComposeTextPlaceholder, axis: .vertical)
                        .disabled(viewModel.isRecadoPublished)

                    optionRows
                        .disabled(viewModel.isRecadoPublished)

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .mdTypography(.bodyMedium)
                            .foregroundStyle(.md(.error))
                    }
                }
                .padding(MDSpacing.s24)
            }
            .fmTracksTopBarScroll($isScrolled)
            .disabled(viewModel.isSubmitting)
        }
        .mdBackground(.surface)
        #if os(macOS)
        // A tela é quem sabe de quanto espaço precisa (plano 02-13 <planner_assumptions>
        // item 1): as dimensões mínimas da folha grande de macOS vêm dos tokens do contrato
        // (02-UI-SPEC.md § Addendum 2, D-13 "Presentation").
        .frame(
            minWidth: FMAppMetrics.composeSheetMinWidth,
            minHeight: FMAppMetrics.composeSheetMinHeight
        )
        #endif
        .sheet(isPresented: $isMentionPickerPresented) {
            // Folha aninhada mantém o estilo e o arredondamento de folha que já tem — a
            // supersessão de apresentação vale para o compose, não para as folhas que nascem
            // dele (02-UI-SPEC.md § Addendum 2, Supersessão item 1).
            MentionPickerView(initiallySelected: viewModel.selectedMentions.map(\.userID)) { mentions in
                viewModel.setMentions(mentions)
            }
        }
        .sheet(isPresented: $isLocationSearchPresented) {
            // Folha de busca de localização (D-12, plano 02-10) — aninhada do mesmo jeito
            // que a folha de menção acima; o retorno é o lugar resolvido (nome editável +
            // coordenada instantânea da escolha).
            LocationSearchView { resolved in
                viewModel.setLocation(name: resolved.name, lat: resolved.lat, lng: resolved.lng)
            }
        }
        .sheet(isPresented: $isReminderConfigPresented) {
            // Folha de configuração do lembrete (D-16, plano 02-15) — aninhada ao lado
            // das duas acima (as três convivem; nenhuma vira a outra). Abre pré-preenchida
            // quando já há lembrete escolhido; sem lembrete, os padrões de abertura do
            // contrato moram na própria folha.
            ReminderConfigView(
                initialEventAt: viewModel.selectedReminder?.eventAt,
                initialOffset: viewModel.selectedReminder.flatMap { ReminderOffset(rawValue: $0.remindOffsetSeconds) }
            ) { eventAt, offset in
                viewModel.setReminder(eventAt: eventAt, remindOffsetSeconds: offset.rawValue)
            }
        }
        .task {
            // Leitura do estado de autorizacao na entrada da tela — liga o aviso
            // discreto SÓ quando negado neste aparelho (D-16).
            await viewModel.refreshNotificationAuthorizationState()
        }
    }

    // MARK: - Barra superior (D-13)

    /// Três posições (02-UI-SPEC.md § Addendum 2, D-13 "Top bar"): cancelar à esquerda em
    /// texto — continua fechando na hora, sem diálogo de descarte (backstop consciente do
    /// contrato: a tela cheia do iOS já remove o fechamento por gesto, então o risco de perda
    /// acidental é menor, não maior); título no papel de cabeçalho da barra do Material;
    /// enviar à direita em texto na cor de destaque (o mesmo uso reservado de destaque de
    /// antes, relocado da folha para a barra — não um uso novo).
    private var topBar: some View {
        MDTopAppBar(title: title, isScrolled: isScrolled) {
            Button(FMCopy.cancelButtonLabel) {
                dismiss()
            }
            .buttonStyle(.md(.text))
            .disabled(viewModel.isSubmitting)
        } trailing: {
            submitButton
        }
    }

    /// A regra de habilitação é **exatamente** `viewModel.canSubmit`, sem nenhuma condição
    /// extra escrita aqui (T-02-77). Enquanto o envio está em voo, esta posição vira um
    /// indicador de progresso inline. A tela só fecha quando o view model pede
    /// (`closeCompose`, resultado `.published`); bloqueio pela dica de lembrete e falha de
    /// foto mantêm a tela aberta (A12, A13), com as fotos falhadas e sua retentativa
    /// visíveis (D-01).
    @ViewBuilder
    private var submitButton: some View {
        if viewModel.isSubmitting {
            ProgressView()
        } else {
            Button {
                Task {
                    // Quem decide fechar é o view model (A12): só quando tudo foi publicado.
                    await viewModel.submit(onSuccess: { recado in onSuccess(recado) }, closeCompose: { dismiss() })
                }
            } label: {
                Text(ctaLabel)
            }
            .buttonStyle(.md(.text))
            .disabled(!viewModel.canSubmit)
        }
    }

    // MARK: - Fotos (plano 02-06 Task 1/2; reapresentadas pelo plano 02-13 Task 2)

    /// Fotos lideram o compose (a inversão do Instagram — D-13 corpo item 1): sem nenhuma
    /// foto, o convite grande de largura inteira É o próprio seletor de fotos; com fotos, o
    /// carrossel quadrado de largura inteira no lugar da antiga tira de miniaturas
    /// (Supersessão item 4). O `onChange` da seleção mora aqui, uma vez só — o seletor tem
    /// dois rótulos possíveis (convite grande / linha compacta) e o carregamento dos bytes
    /// não pode rodar em dobro.
    private var photoSection: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s8) {
            if viewModel.stagedPhotos.isEmpty {
                photoInvite
            } else {
                stagedPhotoCarousel

                HStack(spacing: MDSpacing.s8) {
                    addPhotosButton
                    Text(viewModel.stagedPhotoCounterLabel)
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(.md(.onSurfaceVariant))
                }
            }

            if let photoCapMessage = viewModel.photoCapMessage {
                Text(photoCapMessage)
                    .mdTypography(.bodyMedium)
                    .foregroundStyle(.md(.onSurfaceVariant))
            }
        }
        .onChange(of: photoPickerSelection) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task {
                let inputs = await Self.loadStagedPhotoInputs(from: newItems)
                viewModel.addPhotos(inputs)
                photoPickerSelection = []
            }
        }
    }

    /// Convite grande sem nenhuma foto anexada: glifo de foto com sinal de mais mais a cópia
    /// de adicionar fotos (papel de corpo, tom de apoio), centrados sobre a superfície
    /// `surfaceContainerHighest` com o arredondamento médio e a altura mínima declarada
    /// pelo contrato. É o rótulo do próprio seletor de fotos — não um botão separado que
    /// abre um seletor (D-13 corpo item 1); substitui o antigo espaçamento vertical extra em
    /// volta do botão de adicionar (Supersessão item 2).
    private var photoInvite: some View {
        // O rótulo é montado aqui, no ator principal, e entra no fechamento do seletor já
        // pronto: o fechamento não é isolado e não pode chamar `mdTypography` direto.
        let label = PhotoInviteLabel()

        return PhotosPicker(
            selection: $photoPickerSelection,
            maxSelectionCount: max(0, ComposeRecadoViewModel.maxPhotos - viewModel.stagedPhotos.count),
            matching: .images
        ) {
            label
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.canAddMorePhotos)
    }

    /// Linha compacta de adicionar mais fotos + contador, mostrada logo abaixo do carrossel
    /// quando já há fotos anexadas — mesmas cópias e mesma regra de sempre (o seletor
    /// desabilita ao chegar no teto de dez). A escuta da seleção mora em `photoSection`.
    private var addPhotosButton: some View {
        let label = MDButtonLabel(title: FMCopy.muralComposeAddPhotosCTA, systemImage: "photo.badge.plus")

        return PhotosPicker(
            selection: $photoPickerSelection,
            maxSelectionCount: max(0, ComposeRecadoViewModel.maxPhotos - viewModel.stagedPhotos.count),
            matching: .images
        ) {
            label
        }
        .buttonStyle(.md(.outlined))
        .disabled(!viewModel.canAddMorePhotos)
    }

    /// Carrega os bytes de cada item selecionado e lê os dois metadados — o `Content-Type`
    /// real e a data de captura EXIF (D-11) — dos mesmos bytes já carregados, numa única
    /// chamada de `loadTransferable` por item; nunca confia numa extensão de arquivo, que o
    /// seletor nem sempre expõe. Item cujo carregamento falha é descartado em silêncio (a
    /// pessoa pode selecionar de novo); nenhum estado quebrado chega a `addPhotos`.
    private static func loadStagedPhotoInputs(from items: [PhotosPickerItem]) async -> [ComposeRecadoViewModel.StagedPhotoInput] {
        var inputs: [ComposeRecadoViewModel.StagedPhotoInput] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            inputs.append(.init(
                data: data,
                contentType: PhotoMetadataReader.contentType(for: data),
                capturedAt: PhotoMetadataReader.capturedAt(for: data)
            ))
        }
        return inputs
    }

    /// Carrossel quadrado de largura inteira das fotos anexadas — o mesmo componente e a
    /// mesma proporção (1:1) que o cartão do feed já usa (`RecadoCard.photoCarousel`), uma
    /// página por foto; o indicador de pontos só aparece com 2+ itens, regra do próprio
    /// componente. Cantos no arredondamento médio (aqui não há o cartão do feed em volta para
    /// herdar o recorte).
    private var stagedPhotoCarousel: some View {
        FMPhotoCarousel(items: viewModel.stagedPhotos) { photo in
            stagedPhotoPage(photo)
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(MDRoundedShape(.medium))
    }

    /// Uma página do carrossel: a imagem dos bytes já carregados (mesma ramificação por
    /// plataforma da antiga miniatura — movida, não reescrita), com a sobreposição de estado
    /// de envio da página e o botão de remover no canto superior direito. Esta sobreposição é
    /// o único sinal de que uma foto falhou (T-02-79) — sem ela, uma foto falhada ficaria
    /// idêntica a uma enviada e a pessoa publicaria achando que anexou o que não anexou.
    private func stagedPhotoPage(_ photo: ComposeRecadoViewModel.StagedPhoto) -> some View {
        ZStack(alignment: .topTrailing) {
            thumbnailImage(for: photo)
                .clipped()
                .overlay {
                    stagedPhotoStateOverlay(photo)
                }
                // Legenda de data de captura (D-11, plano 02-09) no canto inferior ESQUERDO
                // com recuo de MDSpacing.s8 — o centro inferior é dos pontos de página e o
                // superior direito é do estado de envio/remover: as três não competem. A
                // publicação ainda não aconteceu, então "hoje" é o dia iminente do post; o
                // componente decide sozinho se aparece (só quando o dia difere).
                .overlay(alignment: .bottomLeading) {
                    if let capturedAt = photo.capturedAt {
                        FMPhotoDateBadge(capturedAt: capturedAt, postedAt: Date())
                            .padding(MDSpacing.s8)
                    }
                }

            if viewModel.canRemovePhoto(id: photo.id) {
                removeStagedPhotoButton(photo)
            }
        }
    }

    @ViewBuilder
    private func thumbnailImage(for photo: ComposeRecadoViewModel.StagedPhoto) -> some View {
        #if os(iOS)
        if let uiImage = UIImage(data: photo.data) {
            Image(uiImage: uiImage).resizable().scaledToFill()
        } else {
            Rectangle().fill(MDRoleStyle(.surfaceContainerHighest))
        }
        #elseif os(macOS)
        if let nsImage = NSImage(data: photo.data) {
            Image(nsImage: nsImage).resizable().scaledToFill()
        } else {
            Rectangle().fill(MDRoleStyle(.surfaceContainerHighest))
        }
        #endif
    }

    /// Indicador de envio sobre a foto. O estilo circular da raiz pinta o arco com `primary`
    /// e ignora `.tint`, o que some sobre foto escurecida; por isso o arco vai num disco de
    /// superfície inversa, com o papel que contrasta com ele em qualquer esquema.
    private var onPhotoProgress: some View {
        ProgressView()
            .progressViewStyle(.mdCircular(indicator: FMProgressRoles.onPhotoDisc.indicator))
            .padding(MDSpacing.s8)
            .background(MDRoleStyle(FMProgressRoles.onPhotoDisc.background), in: Circle())
    }

    /// Véu sobre a foto em preparo: o scrim do Material, com a opacidade do token.
    private var photoScrim: some View {
        Rectangle().fill(MDRoleStyle(MDScrimMetrics.color, opacity: MDScrimMetrics.opacity))
    }

    /// Os quatro estados de envio por foto, preservados como sobreposição da página do
    /// carrossel (antes, da miniatura), decididos por `stagedPhotoOverlay(for:)`: em envio,
    /// véu e progresso; `failed` mostra o véu e o rótulo de falha com ícone de retentativa
    /// sobre superfície inversa (legível sobre qualquer foto), ligado ao método de retentativa
    /// por foto do view-model; `uploaded` não sobrepõe nada.
    @ViewBuilder
    private func stagedPhotoStateOverlay(_ photo: ComposeRecadoViewModel.StagedPhoto) -> some View {
        switch Self.stagedPhotoOverlay(for: photo.uploadState) {
        case .none:
            EmptyView()
        case .progress:
            ZStack {
                photoScrim
                onPhotoProgress
            }
        case .failed:
            ZStack {
                photoScrim
                Button {
                    Task { await viewModel.retryUpload(photoID: photo.id) }
                } label: {
                    FMOnPhotoButtonLabel(FMCopy.muralComposePhotoUploadFailedLabel, systemImage: "arrow.clockwise.circle.fill")
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Só aparece quando `canRemovePhoto(id:)` deixa (A13): foto que já está no recado não
    /// sai pela tela. Botão de ícone tonal no canto superior direito de cada página do
    /// carrossel, com a área tocável mínima do pacote.
    private func removeStagedPhotoButton(_ photo: ComposeRecadoViewModel.StagedPhoto) -> some View {
        MDIconButton(
            systemImage: "xmark",
            accessibilityLabel: FMCopy.muralComposeRemovePhotoAccessibilityLabel,
            variant: .tonal
        ) {
            viewModel.removePhoto(id: photo.id)
        }
        .padding(MDSpacing.s8)
    }

    // MARK: - Linhas de opção (D-13, corpo item 3)

    /// Cada opção do compose é uma linha própria de largura inteira abaixo da legenda, com
    /// `MDSpacing.s16` entre elas (02-UI-SPEC.md § Addendum 2, D-13 corpo item 3).
    private var optionRows: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s16) {
            mentionSection

            // Linha de localização (D-12, plano 02-10) — imediatamente abaixo da linha de
            // marcar alguém, na posição que o plano 02-13 reservou (02-UI-SPEC.md §
            // Addendum 2, D-13 corpo item 3, "Reserved extension point").
            locationSection

            // Linha de lembrete (D-16, plano 02-15) — a ÚLTIMA do bloco, imediatamente
            // depois da localização: a posição é contrato (menção → localização →
            // lembrete), não preferência.
            reminderSection
        }
    }

    // MARK: - Localização (plano 02-10, D-12)

    /// Dois estados (02-UI-SPEC.md § Addendum, D-12 item 1): sem localização, só o botão de
    /// adicionar (mesmo chip de ação do gatilho de menção — nenhuma linha de campo);
    /// com localização, o campo do design system com pino neutro, texto editável e botão de
    /// limpar neutro, ligado às mutações do view-model.
    @ViewBuilder
    private var locationSection: some View {
        if let location = viewModel.selectedLocation {
            FMLocationField(
                text: location.text,
                onTextChange: { viewModel.updateLocationText($0) },
                onClear: { viewModel.clearLocation() }
            )
        } else {
            MDChip(FMCopy.muralComposeAddLocationCTA, kind: .assist, systemImage: "mappin.and.ellipse") {
                isLocationSearchPresented = true
            }
        }
    }

    // MARK: - Lembrete (plano 02-15, D-16)

    /// Dois estados, espelhando exatamente a seção de localização acima: sem lembrete, um
    /// botão com glifo de sino e a cópia de adicionar; com lembrete, o campo do design
    /// system ligado às mutações do view-model, com o toque no resumo reabrindo a folha
    /// pré-preenchida. Logo abaixo do campo, e só quando existirem: o aviso de
    /// notificações desativadas e a dica de combinação inválida — os dois no papel de
    /// rótulo em tom secundário, nunca no tratamento destrutivo (são informação e
    /// orientação, não erro de publicação; o recado salva igual).
    @ViewBuilder
    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: MDSpacing.s4) {
            if let reminder = viewModel.selectedReminder,
               let offset = ReminderOffset(rawValue: reminder.remindOffsetSeconds) {
                FMReminderField(
                    summary: FMCopy.muralComposeReminderSummary(eventAt: reminder.eventAt, offset: offset),
                    onTapSummary: { isReminderConfigPresented = true },
                    onClear: { viewModel.clearReminder() }
                )
            } else {
                MDChip(FMCopy.muralComposeAddReminderCTA, kind: .assist, systemImage: "bell") {
                    isReminderConfigPresented = true
                }
            }

            if viewModel.selectedReminder != nil, viewModel.isNotificationsDenied {
                Text(FMCopy.muralComposeReminderNotificationsOffNotice)
                    .mdTypography(.bodyMedium)
                    .foregroundStyle(.md(.onSurfaceVariant))
            }

            if let hint = viewModel.reminderInvalidHint {
                Text(hint)
                    .mdTypography(.bodyMedium)
                    .foregroundStyle(.md(.onSurfaceVariant))
            }
        }
    }

    // MARK: - Menção (plano 02-06 Task 2)

    @ViewBuilder
    private var mentionSection: some View {
        MDChip(FMCopy.muralComposeMentionPickerTrigger, kind: .assist, systemImage: "person.crop.circle.badge.plus") {
            isMentionPickerPresented = true
        }

        if !viewModel.selectedMentions.isEmpty {
            FMMentionChipRow(mentions: viewModel.selectedMentions)
        }
    }

    private var title: String {
        switch viewModel.mode {
        case .new: FMCopy.muralComposeTitleNew
        case .editing: FMCopy.muralComposeTitleEditing
        }
    }

    private var ctaLabel: String {
        viewModel.submitLabel
    }
}

/// Rótulo do convite grande de foto: glifo, cópia e o bloco de superfície com a altura mínima
/// do contrato. Tipo próprio (e não uma `some View` solta) para poder entrar no fechamento do
/// `PhotosPicker`, que é `@Sendable`.
private struct PhotoInviteLabel: View {
    var body: some View {
        VStack(spacing: MDSpacing.s8) {
            Image(systemName: "photo.badge.plus")
                .mdTypography(.titleLarge)
            Text(FMCopy.muralComposeAddPhotosCTA)
                .mdTypography(.bodyLarge)
        }
        .foregroundStyle(.md(.onSurfaceVariant))
        .frame(maxWidth: .infinity, minHeight: FMAppMetrics.composePhotoInviteMinHeight)
        .background(MDRoleStyle(.surfaceContainerHighest), in: MDRoundedShape(.medium))
        .contentShape(MDRoundedShape(.medium))
    }
}
