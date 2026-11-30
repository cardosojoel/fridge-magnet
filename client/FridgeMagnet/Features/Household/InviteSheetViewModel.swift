import FridgeMagnetShared
import Foundation
import Observation

/// Estado da folha de convite (carregando, carregado ou erro). Saiu de `InviteSheet.swift` para
/// ser testável. A regra de validade é do servidor: a lista só traz convite vivo (A7), e
/// revogar é uma rota só de admin (A6). Aqui só se decide o que mostrar.
@MainActor
@Observable
final class InviteSheetViewModel {
    enum LoadState {
        case loading
        case loaded(InviteDTO)
        case error(message: String)
    }

    private(set) var state: LoadState = .loading

    private let apiClient: APIClient

    init(apiClient: APIClient = APIClient()) {
        self.apiClient = apiClient
    }

    /// Mostra o convite vivo mais recente; sem nenhum vivo, gera um novo.
    func loadOrCreateInvite() async {
        state = .loading
        do {
            let invites = try await apiClient.listInvites()
            if let mostRecent = invites.first {
                state = .loaded(mostRecent)
                return
            }
            let created = try await apiClient.createInvite()
            state = .loaded(created)
        } catch {
            state = .error(message: FMCopy.inviteSheetLoadErrorMessage)
        }
    }

    /// "Gerar novo código": invalida todos os códigos vivos da casa, inclusive os de outro
    /// admin, e mostra um novo. A folha só chama isto depois de o admin confirmar no diálogo.
    /// Dois erros diferentes: se a revogação falhar, não cria nada e diz que não trocou; se
    /// a revogação passou e a criação falhou, os códigos antigos já caíram, então diz que
    /// não gerou o convite. Nos dois casos "Tentar de novo" volta para `loadOrCreateInvite()`,
    /// que lista do servidor e gera um código se não sobrou nenhum vivo.
    func replaceInvite() async {
        state = .loading
        do {
            try await apiClient.revokeInvites()
        } catch {
            state = .error(message: FMCopy.inviteSheetReplaceErrorMessage)
            return
        }
        do {
            let created = try await apiClient.createInvite()
            state = .loaded(created)
        } catch {
            state = .error(message: FMCopy.inviteSheetLoadErrorMessage)
        }
    }
}
