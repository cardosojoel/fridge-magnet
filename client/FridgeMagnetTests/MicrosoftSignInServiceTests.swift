import XCTest
import Synchronization
@testable import FridgeMagnet

private struct FakeCacheFailure: Error {}

/// Dublê do SDK da Microsoft: guarda "contas" em memória como o MSAL guarda no Keychain — o
/// login bem-sucedido deixa a conta dele no cache, e só `removeAllCachedAccounts()` apaga.
/// Nenhum teste abre janela nem toca o Keychain.
private final class FakeMicrosoftIdentityClient: MicrosoftIdentityClient, Sendable {
    private struct State: Sendable {
        var cachedAccounts: [String]
        var accountsSeenWhenFlowOpened: [String]?
        var removeAllCalls = 0
    }

    private let state: Mutex<State>
    private let outcome: Result<MicrosoftSignInResult, MicrosoftSignInError>
    private let removalFails: Bool

    init(
        leftoverAccounts: [String] = [],
        outcome: Result<MicrosoftSignInResult, MicrosoftSignInError>,
        removalFails: Bool = false
    ) {
        self.state = Mutex(State(cachedAccounts: leftoverAccounts))
        self.outcome = outcome
        self.removalFails = removalFails
    }

    var cachedAccounts: [String] { state.withLock { $0.cachedAccounts } }
    var accountsSeenWhenFlowOpened: [String]? { state.withLock { $0.accountsSeenWhenFlowOpened } }
    var removeAllCalls: Int { state.withLock { $0.removeAllCalls } }

    func acquireIdentity() async -> Result<MicrosoftSignInResult, MicrosoftSignInError> {
        let succeeded: Bool
        if case .success = outcome { succeeded = true } else { succeeded = false }
        state.withLock { current in
            current.accountsSeenWhenFlowOpened = current.cachedAccounts
            if succeeded { current.cachedAccounts.append("conta-deste-login") }
        }
        return outcome
    }

    func removeAllCachedAccounts() throws {
        let fails = removalFails
        try state.withLock { current in
            current.removeAllCalls += 1
            if fails { throw FakeCacheFailure() }
            current.cachedAccounts.removeAll()
        }
    }
}

/// Achado A4 do code review de 06/11/2026: o token da Microsoft é usado uma vez na troca por
/// sessão e não fica no aparelho (R3, T04), como o Google já fazia.
final class MicrosoftSignInServiceTests: XCTestCase {
    private let signedIn = MicrosoftSignInResult(identityToken: "ms-id-token", displayName: "Ana")

    func testSuccessfulSignInLeavesNoMicrosoftAccountOnDevice() async {
        let sdk = FakeMicrosoftIdentityClient(outcome: .success(signedIn))
        let service = MicrosoftSignInService(makeClient: { .success(sdk) })

        let result = await service.signIn()

        XCTAssertEqual(try? result.get().identityToken, "ms-id-token")
        XCTAssertEqual(sdk.cachedAccounts, [], "o token da Microsoft cumpriu o papel e não fica no aparelho")
    }

    func testAccountLeftOnDeviceIsRemovedBeforeTheFlowOpens() async {
        let sdk = FakeMicrosoftIdentityClient(leftoverAccounts: ["conta-anterior"], outcome: .success(signedIn))
        let service = MicrosoftSignInService(makeClient: { .success(sdk) })

        _ = await service.signIn()

        XCTAssertEqual(sdk.accountsSeenWhenFlowOpened, [], "quem entrou antes neste aparelho não aparece no fluxo")
        XCTAssertEqual(sdk.cachedAccounts, [])
    }

    func testCancelledSignInAlsoLeavesCacheEmpty() async {
        let sdk = FakeMicrosoftIdentityClient(leftoverAccounts: ["conta-anterior"], outcome: .failure(.cancelled))
        let service = MicrosoftSignInService(makeClient: { .success(sdk) })

        let result = await service.signIn()

        XCTAssertThrowsError(try result.get()) { error in
            XCTAssertEqual(error as? MicrosoftSignInError, .cancelled)
        }
        XCTAssertEqual(sdk.cachedAccounts, [])
    }

    func testCacheRemovalFailureDoesNotBlockSignIn() async {
        let sdk = FakeMicrosoftIdentityClient(outcome: .success(signedIn), removalFails: true)
        let service = MicrosoftSignInService(makeClient: { .success(sdk) })

        let result = await service.signIn()

        XCTAssertEqual(try? result.get().identityToken, "ms-id-token", "recusar o login não apagaria nada")
        XCTAssertEqual(sdk.removeAllCalls, 2, "tenta esvaziar antes e depois do fluxo")
    }

    /// O adaptador real apaga conta por conta com `removeEach`. Uma falha no meio não pode
    /// deixar as contas seguintes no aparelho, e a primeira falha é a que sobe.
    func testRemovingCachedAccountsTriesEveryAccountAndRethrowsTheFirstFailure() {
        struct RemovalFailure: Error, Equatable { let account: String }
        var attempted: [String] = []

        XCTAssertThrowsError(
            try MSALIdentityClient.removeEach(of: ["conta-a", "conta-b", "conta-c", "conta-d"]) { account in
                attempted.append(account)
                if account == "conta-b" || account == "conta-c" { throw RemovalFailure(account: account) }
            }
        ) { error in
            XCTAssertEqual(error as? RemovalFailure, RemovalFailure(account: "conta-b"), "a primeira falha é a que sobe")
        }
        XCTAssertEqual(attempted, ["conta-a", "conta-b", "conta-c", "conta-d"], "uma falha não para a limpeza das outras contas")
    }

    func testRemovingCachedAccountsWithoutFailureDoesNotThrow() {
        var attempted: [String] = []
        XCTAssertNoThrow(try MSALIdentityClient.removeEach(of: ["conta-a", "conta-b"]) { attempted.append($0) })
        XCTAssertEqual(attempted, ["conta-a", "conta-b"])
    }

    /// Sem client ID a fábrica não cria cliente, então não existe fluxo a abrir: o teste
    /// confere só que o erro chega como `configurationFailure` (standby de OAuth, F1-01).
    func testMissingConfigurationIsReportedAsConfigurationFailure() async {
        let service = MicrosoftSignInService(makeClient: { .failure(.configurationFailure) })

        let result = await service.signIn()

        XCTAssertThrowsError(try result.get()) { error in
            XCTAssertEqual(error as? MicrosoftSignInError, .configurationFailure)
        }
    }
}
