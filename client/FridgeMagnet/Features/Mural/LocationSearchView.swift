import MapKit
import MaterialDesign
import SwiftUI

/// Folha de busca de endereço por texto digitado (D-12, plano 02-10) — mesmo molde visual da
/// folha do seletor de membros: `mdSheetStyle()`, título em `MDSheetHeader`, e linhas de
/// resultado em `MDListItem`, a mesma linha do seletor. Nenhum indicador de
/// carregamento é desenhado de propósito: os resultados do completador chegam por atualização
/// a cada tecla (02-UI-SPEC.md, linha "loading | location-search", backstop confirmado pela
/// verificação humana desta onda). Tocar numa linha resolve a escolha em nome + coordenada;
/// no sucesso a folha se fecha devolvendo o lugar por closure; uma falha de resolução mostra
/// a mesma mensagem de erro de busca e mantém a folha aberta.
struct LocationSearchView: View {
    @State private var searchService = LocationSearchService()
    @State private var query = ""
    /// Falha ao resolver uma escolha (distinta da falha de busca do completador) — exibida
    /// com a mesma cópia de erro, inline, e limpa na próxima tecla digitada.
    @State private var resolutionFailed = false
    @Environment(\.dismiss) private var dismiss

    /// Chamado só quando uma escolha resolve com sucesso — devolve o lugar (nome editável +
    /// coordenada instantânea) ao compose; o dismiss por cancelar/gesto não devolve nada.
    let onPick: (ResolvedLocation) -> Void

    var body: some View {
        VStack(spacing: 0) {
            MDSheetHeader(title: FMCopy.muralLocationSearchTitle)

            VStack(alignment: .leading, spacing: MDSpacing.s24) {
                searchField

                if let message = displayedErrorMessage {
                    Text(message)
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(.md(.error))
                } else if showsNoResults {
                    Text(FMCopy.muralLocationSearchNoResults)
                        .mdTypography(.bodyMedium)
                        .foregroundStyle(.md(.onSurfaceVariant))
                }

                resultsArea

                Button(FMCopy.cancelButtonLabel) {
                    dismiss()
                }
                .buttonStyle(.md(.text, fullWidth: true))
            }
            .padding(.horizontal, MDSpacing.s24)
            .padding(.bottom, MDSpacing.s24)
        }
        .mdSheetStyle()
    }

    private var searchField: some View {
        MDTextField(
            text: $query,
            placeholder: FMCopy.muralLocationSearchPlaceholder,
            leadingSystemImage: "magnifyingglass"
        )
        .onChange(of: query) { _, newValue in
            resolutionFailed = false
            searchService.updateQuery(newValue)
        }
    }

    /// A área de resultados está sempre presente (mesmo vazia): nada digitado ainda → vazia,
    /// sem gráfico ou texto extra (o placeholder do campo já carrega a orientação); erro →
    /// vazia, com a mensagem inline acima; populada → uma linha por completion, visualmente
    /// idêntica a uma linha do seletor de membros na mesma superfície: pino à esquerda,
    /// título e subtítulo em `MDListItem`, a mesma linha (e a mesma altura própria) do seletor.
    private var resultsArea: some View {
        List(displayedResults, id: \.self) { completion in
            Button {
                Task { await pick(completion) }
            } label: {
                MDListItem(
                    headline: completion.title,
                    supporting: completion.subtitle.isEmpty ? nil : completion.subtitle,
                    leading: { Image(systemName: "mappin.circle.fill").accessibilityHidden(true) }
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var displayedErrorMessage: String? {
        if let message = searchService.errorMessage { return message }
        return resolutionFailed ? FMCopy.muralLocationSearchError : nil
    }

    /// Com erro visível a área de lista fica presente e vazia (02-UI-SPEC.md, linha
    /// "error | location-search") — as linhas velhas não ficam atrás da mensagem.
    private var displayedResults: [MKLocalSearchCompletion] {
        displayedErrorMessage == nil ? searchService.results : []
    }

    private var showsNoResults: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && searchService.results.isEmpty
    }

    private func pick(_ completion: MKLocalSearchCompletion) async {
        do {
            let resolved = try await searchService.resolve(completion)
            onPick(resolved)
            dismiss()
        } catch {
            resolutionFailed = true
        }
    }
}
