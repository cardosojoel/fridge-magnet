import Foundation
import FridgeMagnetShared
import Observation
import UserNotifications

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Abstração testável sobre `UNUserNotificationCenter.requestAuthorization(options:)` — o
/// método real dispara o prompt do sistema, que não tem como ser exercitado em
/// `PushRegistrationServiceTests` (nenhum teste toca UI do SO). `UNUserNotificationCenter`
/// já satisfaz esta assinatura, então não precisa de nenhum wrapper em produção.
protocol PushAuthorizationRequesting: Sendable {
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    /// Estado atual da permissão de notificação, sem mostrar nada à pessoa.
    func pushAuthorizationStatus() async -> UNAuthorizationStatus
}

extension UNUserNotificationCenter: @retroactive @unchecked Sendable {}
extension UNUserNotificationCenter: PushAuthorizationRequesting {
    func pushAuthorizationStatus() async -> UNAuthorizationStatus {
        await notificationSettings().authorizationStatus
    }
}

/// Pedido de token ao sistema — injetável para os testes contarem as chamadas sem tocar no
/// sistema de verdade.
@MainActor
protocol RemoteNotificationRegistering {
    func registerForRemoteNotifications()
    func unregisterForRemoteNotifications()
}

struct SystemRemoteNotificationRegistrar: RemoteNotificationRegistering {
    func registerForRemoteNotifications() {
        #if os(iOS)
        UIApplication.shared.registerForRemoteNotifications()
        #elseif os(macOS)
        NSApplication.shared.registerForRemoteNotifications()
        #endif
    }

    func unregisterForRemoteNotifications() {
        #if os(iOS)
        UIApplication.shared.unregisterForRemoteNotifications()
        #elseif os(macOS)
        NSApplication.shared.unregisterForRemoteNotifications()
        #endif
    }
}

/// O que a sessão pede ao push do aparelho quando a conta sai daqui (logout ou sessão que
/// acabou) e quando a próxima conta entra.
@MainActor
protocol DevicePushSession: AnyObject {
    /// Devolve o token que o aparelho conhecia (para o logout levar), apaga-o, para todo
    /// registro em andamento e desregistra o aparelho no sistema de avisos.
    func signOutDevice() -> String?
    /// A próxima conta entrou: o aparelho volta a poder ser registrado.
    func resumeAfterSignIn()
}

extension PushRegistrationService: DevicePushSession {}

/// Espera entre tentativas de registro — injetável para `PushRegistrationServiceTests` não
/// esperarem segundos de verdade (2s/8s reais tornariam a suíte lenta e não é isso que o
/// teste quer provar; o que importa é a contagem exata de tentativas, não o tempo real).
protocol PushBackoffSleeping: Sendable {
    func sleep(seconds: Double) async
}

struct RealPushBackoffSleeper: PushBackoffSleeping {
    func sleep(seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

/// Último device token conhecido pelo dispositivo, persistido entre relançamentos (D-15).
/// `UserDefaults`, não Keychain: o device token não é uma credencial de acesso (T-12-04,
/// `<threat_model>` do plano 01-12) — só um identificador de entrega, e o Keychain fica
/// reservado à sessão (D-10, `KeychainTokenStore`).
enum PushDeviceTokenStore {
    private static let key = "com.fridgemagnet.push.lastKnownApnsTokenHex"

    static func save(_ hexToken: String) {
        UserDefaults.standard.set(hexToken, forKey: key)
    }

    static func read() -> String? {
        UserDefaults.standard.string(forKey: key)
    }

    /// Chamado quando o aparelho é desregistrado: depois disso o valor guardado não vale
    /// mais, e o próximo token vem do sistema.
    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

/// Marca se o primer de notificação (plano 01-12, `NotificationPrimerView`) já foi
/// apresentado nesta instalação — D-13/D-14 exigem que ele apareça uma única vez, nunca
/// reaparecendo depois de concedido nem depois de recusado.
enum PushPrimerFlag {
    private static let key = "com.fridgemagnet.push.primerShown"

    static var hasShown: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// Concentra todo o fluxo de push do dispositivo (plano 01-12): pedido de permissão,
/// obtenção do device token pelo delegate do SO, registro no backend com backoff, retomada
/// de um registro pendente no próximo lançamento, e reregistro a cada login/renovação de
/// sessão (D-15). `@MainActor`/`@Observable` — todo o fluxo de UI (`NotificationPrimerView`)
/// e o `AppDelegate`/`NSApplicationDelegateAdaptor` conversam com a mesma instância.
///
/// Zero-trust do `.claude/CLAUDE.md`: este arquivo manda um device token e recebe sucesso ou
/// falha — nenhuma decisão de autorização é tomada aqui (o servidor resolve `userId`/
/// `householdId` sozinho, `DeviceRegistrationRequest` nem carrega esses campos).
@MainActor
@Observable
final class PushRegistrationService {
    /// Exposto (não `private`) para `RootView` construir `SessionStore` sobre esta mesma
    /// instância. Não é mais isso que liga os dois: todo `APIClient()` divide o coordenador de
    /// sessão do app, e o reregistro (`setSessionEstablishedHandler`) vê os logins e as
    /// renovações de qualquer tela.
    let apiClient: APIClient

    private let notificationCenter: any PushAuthorizationRequesting
    private let sleeper: PushBackoffSleeping
    private let remoteRegistrar: any RemoteNotificationRegistering
    /// Ligado por `signOutDevice()`, desligado só por `resumeAfterSignIn()`: entre a saída de
    /// uma conta e a entrada da próxima, nenhum token é guardado, enviado ou pedido ao sistema.
    private var isSignedOutOnDevice = false
    /// Muda a cada saída: uma rodada de tentativas que começou antes para na volta seguinte.
    private var registrationGeneration = 0

    /// "Nem 1, nem infinitas" (must_have do plano 01-12) — exatamente 3 tentativas por
    /// invocação de registro.
    private let maxAttempts = 3
    /// Backoff exponencial (por exemplo 2s, 8s do `<action>` do plano) entre as 3 tentativas
    /// — 2 intervalos para 3 tentativas.
    private let backoffSeconds: [Double] = [2, 8]

    init(
        apiClient: APIClient,
        notificationCenter: any PushAuthorizationRequesting = UNUserNotificationCenter.current(),
        sleeper: PushBackoffSleeping = RealPushBackoffSleeper(),
        remoteRegistrar: any RemoteNotificationRegistering = SystemRemoteNotificationRegistrar()
    ) {
        self.apiClient = apiClient
        self.notificationCenter = notificationCenter
        self.sleeper = sleeper
        self.remoteRegistrar = remoteRegistrar

        // O registro fica no `init` porque esta classe tem uma instância só no app, a do
        // `AppDelegate` (o `SessionStore`, que o SwiftUI pode recriar, registra o aviso dele
        // em `hydrate()`). O aviso mora no coordenador de sessão, um `actor`: a gravação só
        // acontece de dentro de um contexto assíncrono.
        let client = apiClient
        Task { [weak self] in
            await client.setSessionEstablishedHandler { [weak self] in
                await self?.reregisterKnownDeviceTokenIfAny()
            }
        }
    }

    // MARK: - Primer (D-13/D-14, consumido por `NotificationPrimerView`)

    var hasShownPrimer: Bool { PushPrimerFlag.hasShown }

    /// Chamado pelo primer, nos dois caminhos de recusa (botão "Agora não" e prompt do
    /// sistema negado) — nunca reabre o primer depois disso (D-14).
    func markPrimerShown() {
        PushPrimerFlag.hasShown = true
    }

    // MARK: - Fluxo de permissão (chamado pelo primer)

    /// Pede a autorização do sistema (`.alert`, `.badge`, `.sound`) e, se concedida, dispara
    /// o registro remoto (`registerForRemoteNotifications()`), que devolve o device token de
    /// verdade pelo delegate. Uma falha ou recusa aqui nunca lança — quem chamou só lê o
    /// `Bool` devolvido (D-14: negar não pode virar um estado degradado).
    @discardableResult
    func requestAuthorization() async -> Bool {
        markPrimerShown()
        do {
            let granted = try await notificationCenter.requestAuthorization(options: [.alert, .badge, .sound])
            if granted, !isSignedOutOnDevice {
                beginRemoteRegistration()
            }
            return granted
        } catch {
            return false
        }
    }

    private func beginRemoteRegistration() {
        remoteRegistrar.registerForRemoteNotifications()
    }

    // MARK: - Delegate hooks (`AppDelegate`/`NSApplicationDelegateAdaptor`, `FridgeMagnetApp.swift`)

    /// Chamado por `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`. Os
    /// bytes viram hexadecimal, o token é persistido (D-15, sobrevive a relançamento) e o
    /// registro no backend começa.
    func registerDeviceToken(_ tokenData: Data) async {
        // Resposta do sistema a um pedido feito antes da saída da conta: nem guardada, nem enviada.
        guard !isSignedOutOnDevice else { return }
        let hexToken = Self.hexString(from: tokenData)
        PushDeviceTokenStore.save(hexToken)
        await performRegistration(hexToken: hexToken)
    }

    /// Chamado por `application(_:didFailToRegisterForRemoteNotificationsWithError:)`.
    /// Nenhum caminho de push pode derrubar o app (T-12-02/D-14) — não há nada além de log a
    /// fazer aqui; o app continua totalmente utilizável.
    func didFailToRegister(error: Error) {
        // Sem-op intencional além de log futuro (Fase 10 decide a política de logging,
        // `<threat_model>` T-12-04) — nenhum estado do app muda por causa de uma falha do SO.
    }

    // MARK: - Retomada no próximo lançamento (D-15)

    /// Chamado por `applicationDidFinishLaunching`/`application(_:didFinishLaunchingWithOptions:)`.
    /// Se um device token já é conhecido (de um registro anterior, com sucesso ou não), tenta
    /// registrá-lo de novo — cobre tanto "a última tentativa esgotou as 3 tentativas" quanto
    /// "o processo foi encerrado no meio do backoff".
    func resumePendingRegistrationIfNeeded() async {
        guard let hexToken = PushDeviceTokenStore.read() else { return }
        await performRegistration(hexToken: hexToken)
    }

    // MARK: - A cada abertura com casa (achado A16)

    /// Chamado por `RootView` ao chegar à casa e a cada volta do app para o primeiro plano.
    /// Com permissão concedida (inclusive a que a pessoa ligou depois em Ajustes), pede ao
    /// sistema o token atual — ele chega por `registerDeviceToken(_:)` e segue o registro de
    /// sempre. Sem permissão decidida, não faz nada: o pedido do sistema só sai pelo primer.
    func refreshRemoteRegistration() async {
        guard !isSignedOutOnDevice else { return }
        let status = await notificationCenter.pushAuthorizationStatus()
        // A conta pode ter saído enquanto a permissão era lida.
        guard Self.allowsRemoteRegistration(status), !isSignedOutOnDevice else { return }
        remoteRegistrar.registerForRemoteNotifications()
    }

    static func allowsRemoteRegistration(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional:
            return true
        #if os(iOS)
        case .ephemeral:
            return true
        #endif
        default:
            return false
        }
    }

    // MARK: - Conta sai e entra neste aparelho
    // Desregistrar ao sair: decisão do Joel de 29/11/2026; token esquecido, sessão vencida e
    // guardas: decisão do planejador.

    /// Chamado pela sessão antes do logout ir para a rede e quando a sessão acaba. A Apple
    /// garante que o app pode se registrar de novo depois do desregistro, mas não que o token
    /// será o mesmo: por isso o guardado é apagado, e a próxima conta pede o token ao sistema
    /// quando chegar à casa.
    func signOutDevice() -> String? {
        let knownToken = PushDeviceTokenStore.read()
        PushDeviceTokenStore.clear()
        isSignedOutOnDevice = true
        registrationGeneration += 1
        remoteRegistrar.unregisterForRemoteNotifications()
        return knownToken
    }

    /// Chamado pela sessão logo depois de um login que deu certo. De propósito não é o gancho
    /// de sessão estabelecida: ele também dispara na renovação, que pode acontecer durante um
    /// logout e reabriria o registro antes da hora.
    func resumeAfterSignIn() {
        isSignedOutOnDevice = false
    }

    /// Handler registrado em `APIClient.setSessionEstablishedHandler` (o aviso mora em
    /// `SessionCoordinator`) — dispara a cada login (`createSession`) e a cada renovação de
    /// sessão bem-sucedida de qualquer tela (`SessionCoordinator.refresh(forSession:using:revokeDiscarded:)`)
    /// (D-15), numa tarefa própria que não herda o cancelamento da tela. Sem device token
    /// conhecido ainda (ex.: permissão nunca concedida), não há nada a reenviar.
    private func reregisterKnownDeviceTokenIfAny() async {
        guard let hexToken = PushDeviceTokenStore.read() else { return }
        await performRegistration(hexToken: hexToken)
    }

    // MARK: - Registro com retry

    private func performRegistration(hexToken: String) async {
        var attempt = 1
        let generation = registrationGeneration
        while attempt <= maxAttempts {
            guard generation == registrationGeneration, !isSignedOutOnDevice else { return }
            do {
                try await apiClient.registerDevice(
                    DeviceRegistrationRequest(
                        apnsToken: hexToken,
                        platform: Self.currentPlatform,
                        environment: Self.currentEnvironment
                    )
                )
                return
            } catch {
                guard attempt < maxAttempts else {
                    // As 3 tentativas se esgotaram — o token já está persistido
                    // (`PushDeviceTokenStore`), então `resumePendingRegistrationIfNeeded()`
                    // no próximo lançamento (ou o próximo login/renovação) tenta de novo.
                    return
                }
                await sleeper.sleep(seconds: backoffSeconds[attempt - 1])
                attempt += 1
            }
        }
    }

    private static func hexString(from data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    private static var currentPlatform: DevicePlatform {
        #if os(iOS)
        .ios
        #elseif os(macOS)
        .macos
        #endif
    }

    /// D-16 opção c (híbrido, aprovada no `checkpoint:decision` do plano 01-11): o cliente
    /// informa o próprio build (`#if DEBUG` → sandbox, senão produção); o backend corrige o
    /// ambiente gravado na linha uma única vez, no primeiro `BadDeviceToken`
    /// (`PushService.send`, `backend/Sources/App/Push/PushClient.swift`). Nunca inferido dos
    /// bytes do próprio token.
    private static var currentEnvironment: APNSEnvironment {
        #if DEBUG
        .sandbox
        #else
        .production
        #endif
    }
}
