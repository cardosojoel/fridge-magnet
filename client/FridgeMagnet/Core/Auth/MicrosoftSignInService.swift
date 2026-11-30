import Foundation
import MSAL

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Resultado do fluxo real do MSAL na autoridade `common`: o id_token assinado (D-12, usado
/// uma única vez para trocar por sessão no backend e descartado) e o nome de exibição, lido
/// da conta MSAL quando disponível.
struct MicrosoftSignInResult: Sendable {
    var identityToken: String
    var displayName: String?
}

enum MicrosoftSignInError: Error, Equatable {
    case cancelled
    case missingPresentingSurface
    case missingIdentityToken
    case configurationFailure
    case other(String)
}

protocol MicrosoftSignInServiceProtocol: Sendable {
    func signIn() async -> Result<MicrosoftSignInResult, MicrosoftSignInError>
}

/// O pedaço do SDK da Microsoft que o login usa, atrás de um protocolo (achado A4 do code
/// review de 06/11/2026): o teste troca o SDK por um dublê e confere que nenhuma conta fica
/// guardada no aparelho.
protocol MicrosoftIdentityClient {
    /// Abre o fluxo interativo e devolve o id_token e o nome, ou o erro já traduzido.
    func acquireIdentity() async -> Result<MicrosoftSignInResult, MicrosoftSignInError>
    /// Apaga do cache local do SDK toda conta guardada neste aparelho, com os tokens dela.
    func removeAllCachedAccounts() throws
}

/// Ponte entre o MSAL e o contrato de domínio do FridgeMagnet — mesma forma de
/// `AppleSignInService`/`GoogleSignInService`: devolve `(identityToken, displayName?)`.
///
/// Token de terceiro nunca fica no aparelho (D-12, R3): o cache do MSAL é esvaziado antes de
/// abrir o fluxo (sobra de quem entrou antes neste aparelho não aparece) e depois de qualquer
/// resultado, como o Google faz com `signOut()`. Falha ao esvaziar não bloqueia o login: o
/// token já estaria no cache de qualquer jeito, e a próxima tentativa esvazia de novo.
struct MicrosoftSignInService: MicrosoftSignInServiceProtocol {
    typealias ClientFactory = @Sendable () async -> Result<any MicrosoftIdentityClient, MicrosoftSignInError>

    private let makeClient: ClientFactory

    init(makeClient: @escaping ClientFactory = MSALIdentityClient.make) {
        self.makeClient = makeClient
    }

    func signIn() async -> Result<MicrosoftSignInResult, MicrosoftSignInError> {
        let client: any MicrosoftIdentityClient
        switch await makeClient() {
        case .failure(let error):
            return .failure(error)
        case .success(let made):
            client = made
        }
        Self.clearCache(of: client)
        let result = await client.acquireIdentity()
        Self.clearCache(of: client)
        return result
    }

    private static func clearCache(of client: any MicrosoftIdentityClient) {
        try? client.removeAllCachedAccounts()
    }
}

/// Adaptador real do MSAL. A autoridade é sempre `common` — multi-tenant + contas pessoais
/// (D-01, o mesmo requisito que levou `MicrosoftTokenVerifier` a nunca fixar um `iss` literal
/// no backend). A `MSALPublicClientApplication` é recriada a cada login porque o client ID só
/// existe em runtime (lido do `Info.plist`); uma instância guardada não traria benefício e
/// seria um segundo ponto de estado global.
struct MSALIdentityClient: MicrosoftIdentityClient {
    private let application: MSALPublicClientApplication
    private let webviewParameters: MSALWebviewParameters

    /// Lido do `Info.plist` (`MICROSOFT_CLIENT_ID`, substituído pelo XcodeGen a partir do
    /// ambiente no momento de `xcodegen generate` — mesmo padrão de `GIDClientID`).
    private static var clientID: String? {
        Bundle.main.object(forInfoDictionaryKey: "MicrosoftClientID") as? String
    }

    static func make() async -> Result<any MicrosoftIdentityClient, MicrosoftSignInError> {
        guard let clientID = Self.clientID, !clientID.isEmpty else {
            return .failure(.configurationFailure)
        }

        guard let authorityURL = URL(string: "https://login.microsoftonline.com/common") else {
            return .failure(.configurationFailure)
        }

        let application: MSALPublicClientApplication
        do {
            let authority = try MSALAADAuthority(url: authorityURL)
            let config = MSALPublicClientApplicationConfig(clientId: clientID, redirectUri: nil, authority: authority)
            application = try MSALPublicClientApplication(configuration: config)
        } catch {
            return .failure(.configurationFailure)
        }

        #if os(iOS)
        guard let presenter = await Self.topmostViewController() else {
            return .failure(.missingPresentingSurface)
        }
        let webviewParameters = await MSALWebviewParameters(authPresentationViewController: presenter)
        #elseif os(macOS)
        // MSALViewController é NSViewController no macOS — não NSWindow diretamente
        // (MSALWebviewParameters.h) — a janela precisa ter um `contentViewController`.
        guard let presenter = await Self.keyWindow()?.contentViewController else {
            return .failure(.missingPresentingSurface)
        }
        let webviewParameters = await MSALWebviewParameters(authPresentationViewController: presenter)
        #endif

        return .success(MSALIdentityClient(application: application, webviewParameters: webviewParameters))
    }

    func acquireIdentity() async -> Result<MicrosoftSignInResult, MicrosoftSignInError> {
        let interactiveParameters = MSALInteractiveTokenParameters(
            scopes: ["openid", "profile", "email"],
            webviewParameters: webviewParameters
        )
        return await withCheckedContinuation { continuation in
            application.acquireToken(with: interactiveParameters) { result, error in
                continuation.resume(returning: Self.mapResult(result, error))
            }
        }
    }

    /// O app nunca usa o cache do MSAL (o id_token vale uma troca só), então toda conta que
    /// estiver lá é sobra: apaga todas as que o SDK lista para este client ID.
    func removeAllCachedAccounts() throws {
        try Self.removeEach(of: application.allAccounts()) { account in
            try application.remove(account)
        }
    }

    /// Tenta remover cada conta, mesmo depois de uma falha: uma conta que o SDK não conseguiu
    /// apagar não pode deixar as seguintes, com os tokens delas, no aparelho. A primeira falha
    /// sobe no fim, para quem chamou saber que sobrou alguma coisa.
    static func removeEach<Account>(of accounts: [Account], using remove: (Account) throws -> Void) throws {
        var firstFailure: Error?
        for account in accounts {
            do {
                try remove(account)
            } catch {
                if firstFailure == nil { firstFailure = error }
            }
        }
        if let firstFailure { throw firstFailure }
    }

    private static func mapResult(
        _ result: MSALResult?,
        _ error: Error?
    ) -> Result<MicrosoftSignInResult, MicrosoftSignInError> {
        if let error {
            let nsError = error as NSError
            if nsError.domain == MSALErrorDomain, nsError.code == MSALError.userCanceled.rawValue {
                return .failure(.cancelled)
            }
            return .failure(.other(error.localizedDescription))
        }
        guard let result, let idToken = result.idToken else {
            return .failure(.missingIdentityToken)
        }
        let displayName = result.account.username
        return .success(MicrosoftSignInResult(identityToken: idToken, displayName: displayName))
    }

    #if os(iOS)
    @MainActor
    private static func topmostViewController() -> UIViewController? {
        guard
            let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
            let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController
        else {
            return nil
        }
        var top = root
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
    #elseif os(macOS)
    @MainActor
    private static func keyWindow() -> NSWindow? {
        NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first
    }
    #endif
}
