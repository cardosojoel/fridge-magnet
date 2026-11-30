import Foundation
import FridgeMagnetShared
import Observation

/// Estado observável de sessão, hidratado do Keychain no lançamento do app. `RootView` só
/// reflete `state` — nenhuma decisão de acesso é tomada aqui: casa e papel vêm sempre do que
/// o servidor respondeu (`GET /api/v1/households/current`), nunca de um valor assumido
/// localmente (T-05-06).
@MainActor
@Observable
final class SessionStore {
    private(set) var state: FMAppState = .loading
    private(set) var currentUser: UserDTO?
    private(set) var household: HouseholdDTO?
    /// Muda a cada login e a cada fim de sessão. Uma resposta que estava a caminho só vale se
    /// a sessão ainda for a mesma de quando a chamada saiu: a de quem já saiu da conta, ou de
    /// uma conta anterior, é descartada.
    private var sessionGeneration = 0

    private let apiClient: APIClient
    private let notificationClearer: any AccountNotificationClearing
    /// Push do aparelho. Nulo só em previews e testes; no app, `RootView` passa o serviço de
    /// push do `AppDelegate`.
    private let devicePush: (any DevicePushSession)?

    init(
        apiClient: APIClient = APIClient(),
        notificationClearer: (any AccountNotificationClearing)? = nil,
        devicePush: (any DevicePushSession)? = nil
    ) {
        self.apiClient = apiClient
        self.notificationClearer = notificationClearer ?? RecadoReminderScheduler()
        self.devicePush = devicePush
    }

    /// Chamado no `.task` de `RootView` (e de novo pelas telas de entrada na casa, que pedem
    /// para reconfirmar o estado). Antes de tudo, esta instância passa a receber o aviso de
    /// sessão encerrada de TODAS as telas (o aviso mora no coordenador de sessão, dividido por
    /// todo `APIClient()` do app); registrar de novo só substitui o registro anterior. O
    /// registro fica aqui, e não no `init`, de propósito: o SwiftUI pode criar e descartar um
    /// `SessionStore` a cada reconstrução de `RootView`, e só a instância que o `@State` guarda
    /// chega a hidratar. `self` fraco: o coordenador vive o app inteiro.
    ///
    /// Sem sessão salva → `.signedOut` direto, sem tocar a rede. Com sessão salva, reconfirma
    /// casa/papel no servidor — se o token de acesso estiver vencido, a renovação acontece
    /// sozinha (D-09); se ela falhar, o aviso já levou a `.signedOut` antes do erro subir.
    func hydrate() async {
        await apiClient.setSessionExpiredHandler { [weak self] in
            await self?.handleSessionExpired()
        }
        guard KeychainTokenStore.read() != nil else {
            state = .signedOut
            return
        }
        await resolveHouseholdState(fallbackHadHousehold: false)
    }

    /// Chamado por `LoginView` após `AppleSignInService` devolver um identity token válido.
    /// Lança para a view decidir a mensagem de erro — `SessionStore` não sabe de `FMCopy`.
    func signIn(provider: AuthProvider, identityToken: String, displayName: String?, gender: Gender?) async throws {
        let response = try await apiClient.createSession(
            provider: provider,
            identityToken: identityToken,
            displayName: displayName,
            gender: gender
        )
        sessionGeneration += 1
        devicePush?.resumeAfterSignIn()
        currentUser = response.user
        await resolveHouseholdState(fallbackHadHousehold: response.household != nil)
    }

    /// Sair da conta encerra a sessão neste aparelho de qualquer jeito, com ou sem rede e sem
    /// esperar a resposta do servidor: primeiro o aparelho sai do sistema de avisos e esquece
    /// o token (decisão do Joel de 29/11/2026), depois a tela volta ao login e a sessão salva
    /// é apagada, e só então o logout segue para o servidor, levando o token do aparelho. O
    /// servidor só revoga a sessão e para de mandar avisos para este aparelho; se a rede
    /// falhar, nada aqui muda. Volta quando a chamada ao servidor termina ou falha.
    func signOut() async {
        let deviceToken = devicePush?.signOutDevice()
        markSignedOut()
        let serverLogout = await apiClient.beginLogout(apnsToken: deviceToken)
        await notificationClearer.clearAccountNotifications()
        await serverLogout?.value
    }

    /// Sinalizado por `APIClient` quando uma renovação de 401 falha (refresh ausente,
    /// expirado ou revogado) — a única forma de `.signedOut` acontecer depois do app já ter
    /// mostrado uma tela autenticada. O aparelho também sai do sistema de avisos: sem sessão,
    /// não há como avisar o servidor.
    func handleSessionExpired() async {
        _ = devicePush?.signOutDevice()
        await endLocalSession()
    }

    /// A conta deixou de valer aqui: some também tudo o que ela tinha na Central de
    /// Notificações e nos lembretes pendentes.
    private func endLocalSession() async {
        markSignedOut()
        await notificationClearer.clearAccountNotifications()
    }

    private func markSignedOut() {
        sessionGeneration += 1
        currentUser = nil
        household = nil
        state = .signedOut
    }

    /// Chamado por `HouseholdViewModel.leaveHousehold(confirmingDeletionOf:)` quando o servidor
    /// responde 403 à saída (a casa já não existe para esta pessoa) — reconfirma o estado da
    /// casa no mesmo caminho que `hydrate()`/`signIn()` usam (`GET /households/current`,
    /// agora sem casa) e deriva `.needsHousehold` a partir
    /// disso. Sem navegação imperativa: `RootView` só reflete `state`, o mesmo estado
    /// derivado estabelecido no plano 01-07 (D-02).
    func refreshHouseholdState() async {
        await resolveHouseholdState(fallbackHadHousehold: false)
    }

    /// Marca da sessão de agora. Quem manda um pedido que, ao dar certo, muda o estado da casa
    /// (`HouseholdViewModel.leaveHousehold`) guarda a marca antes de enviar e a devolve a
    /// `householdEnded(sessionMark:)`: a resposta que chega depois de uma troca de sessão não
    /// vale mais.
    var sessionMark: Int { sessionGeneration }

    /// O servidor confirmou (204) a saída ou a exclusão da casa. Diferente de
    /// `refreshHouseholdState()`, não depende da rede, que pode cair logo depois e jogar no ramo
    /// de falha sem limpar os lembretes. Como `resolveHouseholdState`, descarta a resposta de
    /// uma sessão que já acabou: a exclusão da casa apaga as fotos antes de responder e pode
    /// demorar, e nesse meio tempo a pessoa pode ter saído da conta, ou outra pessoa pode ter
    /// entrado no mesmo aparelho; o 204 atrasado não mexe no estado nem nos avisos da conta nova.
    func householdEnded(sessionMark: Int) async {
        guard sessionMark == sessionGeneration else { return }
        household = nil
        state = .needsHousehold
        await notificationClearer.clearAccountNotifications()
    }

    private func resolveHouseholdState(fallbackHadHousehold: Bool) async {
        let generation = sessionGeneration
        do {
            let current = try await apiClient.currentHousehold()
            // A pessoa saiu (ou saiu e entrou com outra conta) enquanto a resposta vinha.
            guard generation == sessionGeneration else { return }
            if let household = current {
                self.household = household
                state = .inHousehold
            } else {
                // O servidor confirmou que não há casa (saiu ou foi removido): os lembretes
                // da casa antiga não podem continuar tocando. O ramo de falha de rede abaixo
                // NÃO limpa — sem rede não é prova de nada.
                self.household = nil
                state = .needsHousehold
                await notificationClearer.clearAccountNotifications()
            }
        } catch APIClientError.sessionExpired {
            // A sessão mudou desde que esta chamada saiu (a pessoa saiu, ou saiu e entrou com
            // outra conta): o erro é só desta chamada antiga, o aviso não veio de propósito, e
            // agir aqui derrubaria a sessão nova.
            guard generation == sessionGeneration else { return }
            // Normalmente o aviso do coordenador já levou a `.signedOut` antes deste erro
            // subir. Se não levou (nenhum `SessionStore` hidratado registrou o aviso), leva
            // agora — sem repetir a limpeza e o desregistro do aparelho quando o aviso já fez
            // o trabalho.
            if state != .signedOut {
                await handleSessionExpired()
            }
        } catch APIClientError.sessionUnavailable {
            // O Keychain não pôde ser lido agora (aparelho ainda não desbloqueado desde que
            // ligou): a sessão continua guardada e nada prova que a casa mudou. O estado fica
            // como está; a próxima tentativa lê de novo. Não cai no ramo de falha de rede
            // abaixo, que levaria ao gate de casa.
            return
        } catch {
            // Falha de rede transitória ao reconfirmar (não é sessão encerrada): cai para o
            // que o login acabou de informar, sem travar em `.loading` para sempre.
            guard generation == sessionGeneration else { return }
            state = fallbackHadHousehold ? .inHousehold : .needsHousehold
        }
    }
}
