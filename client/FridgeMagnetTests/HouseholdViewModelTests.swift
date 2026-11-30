import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Transporte falso que roteia por caminho/método entre `GET .../current`,
/// `GET .../members` e `DELETE .../membership` — dono deste arquivo, sem estado
/// compartilhado com os stubs de outros arquivos de teste (mesmo padrão documentado em
/// `JoinByCodeViewModelTests.swift`). `actor` porque `HouseholdViewModel.leaveHousehold()`
/// precisa observar a "casa" desaparecer depois do sucesso — `setHouseholdResponse(_:)`
/// troca a resposta programada no momento certo, em vez de simular um servidor stateful de
/// verdade.
private actor HouseholdStubTransport: APIClientTransport {
    enum Response {
        case household(HouseholdDTO)
        case members([MemberDTO])
        case noHousehold
        case noContent
        case apiError(APIErrorCode, status: Int)
    }

    private var householdResponse: Response
    private let membersResponse: Response
    private let deleteMembershipResponse: Response
    /// Corpo de cada `DELETE .../membership` recebido (`nil` = sem corpo), para provar o que
    /// o cliente manda como confirmação de apagar a casa.
    private(set) var deleteMembershipBodies: [Data?] = []
    /// Quando ligado, o `DELETE .../membership` fica parado até `releaseDelete()`: o servidor
    /// apagando as fotos da casa antes de responder.
    private var holdsDelete = false
    private var heldDelete: CheckedContinuation<Void, Never>?
    private var deleteArrivalWaiters: [CheckedContinuation<Void, Never>] = []

    init(household: Response, members: Response, deleteMembership: Response) {
        self.householdResponse = household
        self.membersResponse = members
        self.deleteMembershipResponse = deleteMembership
    }

    func setHouseholdResponse(_ response: Response) {
        householdResponse = response
    }

    func holdDeleteMembership() {
        holdsDelete = true
    }

    /// Volta quando o `DELETE` chegou ao transporte (e está sendo segurado).
    func waitForDeleteArrival() async {
        guard deleteMembershipBodies.isEmpty else { return }
        await withCheckedContinuation { deleteArrivalWaiters.append($0) }
    }

    func releaseDelete() {
        holdsDelete = false
        heldDelete?.resume()
        heldDelete = nil
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        let path = url.path
        let method = request.httpMethod ?? "GET"

        if method == "DELETE", path.hasSuffix("/membership") {
            deleteMembershipBodies.append(request.httpBody)
            let waiters = deleteArrivalWaiters
            deleteArrivalWaiters = []
            waiters.forEach { $0.resume() }
            if holdsDelete {
                await withCheckedContinuation { heldDelete = $0 }
            }
            return try Self.encode(deleteMembershipResponse, url: url)
        }
        if method == "GET", path.hasSuffix("/members") {
            return try Self.encode(membersResponse, url: url)
        }
        if method == "GET", path.hasSuffix("/current") {
            return try Self.encode(householdResponse, url: url)
        }
        fatalError("rota não esperada no teste: \(method) \(path)")
    }

    private static func encode(_ response: Response, url: URL) throws -> (Data, HTTPURLResponse) {
        switch response {
        case .household(let dto):
            let data = try ServerWire.encoder.encode(dto)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .members(let dtos):
            let data = try ServerWire.encoder.encode(dtos)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .noHousehold:
            return (Data(), HTTPURLResponse(url: url, statusCode: 403, httpVersion: nil, headerFields: nil)!)
        case .noContent:
            return (Data(), HTTPURLResponse(url: url, statusCode: 204, httpVersion: nil, headerFields: nil)!)
        case .apiError(let code, let status):
            let data = try ServerWire.encoder.encode(APIErrorResponse(code: code, message: "erro de teste"))
            return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }
}

/// Cobre os três primeiros itens testáveis em isolamento (sem SwiftUI/simulador) do
/// `<behavior>` da Task 2 do plano 01-10: regras de `canRemove(_:)`, saída com sucesso
/// limpando a casa em cache no `SessionStore` (e derivando `.needsHousehold`, D-02), e o
/// bloqueio de último admin mostrando a mensagem inline sem descartar a lista carregada.
@MainActor
final class HouseholdViewModelTests: XCTestCase {
    private func url() -> URL { URL(string: "http://test.local")! }

    private func makeMember(name: String, role: MemberRole, isSelf: Bool) -> MemberDTO {
        MemberDTO(id: UUID(), userID: UUID(), displayName: name, role: role, joinedAt: Date(), isSelf: isSelf)
    }

    // MARK: canRemove(_:)

    func testCanRemoveIsFalseForOwnRowAndTrueForOtherRowsWhenRequesterIsAdmin() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let other = makeMember(name: "Outro", role: .adulto, isSelf: false)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 2, myRole: .admin)

        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me, other]), deleteMembership: .noContent
        )
        let client = APIClient(transport: transport, baseURL: url())
        let sessionStore = SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer())
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        XCTAssertFalse(sut.canRemove(me), "a própria linha nunca é removível pelo botão, mesmo sendo admin")
        XCTAssertTrue(sut.canRemove(other), "admin pode remover qualquer outra linha")
    }

    func testCanRemoveIsFalseForEveryRowWhenRequesterIsNotAdmin() async {
        let me = makeMember(name: "Eu", role: .adulto, isSelf: true)
        let other = makeMember(name: "Outro", role: .adulto, isSelf: false)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 2, myRole: .adulto)

        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me, other]), deleteMembership: .noContent
        )
        let client = APIClient(transport: transport, baseURL: url())
        let sessionStore = SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer())
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        XCTAssertFalse(sut.canRemove(me))
        XCTAssertFalse(sut.canRemove(other), "não-admin nunca vê a ação de remover, nem nas linhas alheias")
    }

    func testDelayedLeaveSuccessAfterSignOutDoesNotMoveSessionOrClearAgain() async {
        KeychainTokenStore.save(TokenPair(accessToken: "access", refreshToken: "refresh-hv-1"))
        defer { KeychainTokenStore.delete() }
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]), deleteMembership: .noContent
        )
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(
            apiClient: client, notificationClearer: clearer, devicePush: FakeDevicePushSession()
        )
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await transport.holdDeleteMembership()
        let leaving = Task { await sut.leaveHousehold(confirmingDeletionOf: household.id) }
        await transport.waitForDeleteArrival()

        // A pessoa sai da conta com o servidor ainda apagando a casa; a conta já saiu da tela.
        await sessionStore.handleSessionExpired()
        XCTAssertEqual(sessionStore.state, .signedOut)
        let clearsBeforeAnswer = clearer.clearCount
        await transport.releaseDelete()
        await leaving.value

        XCTAssertEqual(sessionStore.state, .signedOut, "o 204 atrasado não leva quem saiu da conta ao gate da casa")
        XCTAssertEqual(clearer.clearCount, clearsBeforeAnswer)
    }

    // MARK: leaveHousehold() — sucesso limpa a casa em cache e deriva .needsHousehold

    func testLeaveHouseholdSuccessClearsCachedHouseholdAndMovesSessionToNeedsHousehold() async {
        let admin = makeMember(name: "Admin", role: .admin, isSelf: false)
        let me = makeMember(name: "Eu", role: .adulto, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 2, myRole: .adulto)

        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([admin, me]), deleteMembership: .noContent
        )
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        // Depois que a saída é confirmada pelo servidor, a próxima leitura de
        // `currentHousehold()` (feita por `SessionStore.refreshHouseholdState()`) precisa
        // devolver "sem casa" — é isso que o servidor real devolveria depois de uma
        // `DELETE .../membership` bem-sucedida.
        await transport.setHouseholdResponse(.noHousehold)
        await sut.leaveHousehold()

        XCTAssertNil(sessionStore.household, "sucesso na saída limpa a casa em cache no SessionStore")
        XCTAssertEqual(sessionStore.state, .needsHousehold, "RootView reage voltando para o gate de criar-ou-entrar (D-02)")
        XCTAssertNil(sut.actionErrorMessage)
        XCTAssertEqual(clearer.clearCount, 1, "a saída confirmada pelo servidor limpa os lembretes da casa")
    }

    // MARK: lastAdmin — mensagem inline, lista intacta

    func testLastAdminBlockShowsInlineMessageAndKeepsListIntact() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let other = makeMember(name: "Outro", role: .adulto, isSelf: false)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 2, myRole: .admin)

        let transport = HouseholdStubTransport(
            household: .household(household),
            members: .members([me, other]),
            deleteMembership: .apiError(.lastAdmin, status: 409)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let sessionStore = SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer())
        // Popula sessionStore.household/state antes do teste, como o RootView real já teria
        // feito ao chegar nesta tela — sem isso, `household` começaria `nil` de qualquer
        // forma (sucesso ou falha), e a asserção abaixo não provaria nada.
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.leaveHousehold()

        XCTAssertEqual(sut.actionErrorMessage, FMCopy.householdLastAdminBlockMessage)
        XCTAssertEqual(sessionStore.state, .inHousehold, "um lastAdmin nunca move a sessão para fora da casa")
        XCTAssertNotNil(sessionStore.household, "a casa em cache não é limpa quando a saída é recusada")
        guard case .loaded(let loadedHousehold, let members) = sut.state else {
            return XCTFail("a lista deve continuar carregada, sem trocar de estado por causa do bloqueio")
        }
        XCTAssertEqual(loadedHousehold.id, household.id)
        XCTAssertEqual(members.count, 2)
    }

    // MARK: sair sendo a única pessoa (A8)

    func testLeaveAsSoleMemberAsksToDeleteHouseholdAndOthersAskPlainLeave() {
        let alone = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let shared = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 2, myRole: .admin)
        XCTAssertEqual(HouseholdViewModel.leaveConfirmation(for: alone), .deleteHousehold(householdID: alone.id), "o pedido nomeia a casa em tela")
        XCTAssertEqual(HouseholdViewModel.leaveConfirmation(for: shared), .leave)
        XCTAssertEqual(HouseholdViewModel.leaveConfirmation(for: nil), .leave, "sem casa carregada, o servidor decide")
    }

    func testRequestLeaveUsesLoadedMemberCount() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(household: .household(household), members: .members([me]), deleteMembership: .noContent)
        let client = APIClient(transport: transport, baseURL: url())
        let sut = HouseholdViewModel(apiClient: client, sessionStore: SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer()))
        await sut.load()

        sut.requestLeave()

        XCTAssertEqual(sut.pendingLeaveConfirmation, .deleteHousehold(householdID: household.id))
        sut.cancelLeave()
        XCTAssertNil(sut.pendingLeaveConfirmation)
    }

    func testConfirmDeleteSendsExplicitConfirmationAndEndsHouseholdOnDevice() async throws {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(household: .household(household), members: .members([me]), deleteMembership: .noContent)
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.confirmLeave(.deleteHousehold(householdID: household.id))

        let bodies = await transport.deleteMembershipBodies
        let sent = try JSONDecoder().decode(LeaveHouseholdRequest.self, from: try XCTUnwrap(bodies.last ?? nil))
        XCTAssertEqual(sent.confirmsDeletionOfHouseholdID, household.id, "a confirmação vai explícita e nomeia a casa mostrada")
        XCTAssertEqual(sessionStore.state, .needsHousehold, "volta para criar ou entrar com código")
        XCTAssertNil(sessionStore.household)
        XCTAssertEqual(clearer.clearCount, 1, "os lembretes da casa apagada saem do aparelho")
        XCTAssertNil(sut.pendingLeaveConfirmation)
    }

    func testConfirmPlainLeaveSendsNoBody() async {
        let admin = makeMember(name: "Admin", role: .admin, isSelf: false)
        let me = makeMember(name: "Eu", role: .adulto, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 2, myRole: .adulto)
        let transport = HouseholdStubTransport(household: .household(household), members: .members([admin, me]), deleteMembership: .noContent)
        let client = APIClient(transport: transport, baseURL: url())
        let sut = HouseholdViewModel(apiClient: client, sessionStore: SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer()))
        await sut.load()

        await sut.confirmLeave(.leave)

        let bodies = await transport.deleteMembershipBodies
        XCTAssertEqual(bodies.count, 1)
        XCTAssertNil(bodies[0], "saída comum não manda confirmação de apagar")
    }

    func testServerAskingForConfirmationOpensDeleteDialog() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]),
            deleteMembership: .apiError(.householdDeletionNotConfirmed, status: 409)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let sessionStore = SessionStore(apiClient: client, notificationClearer: FakeAccountNotificationClearer())
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.confirmLeave(.leave)

        XCTAssertEqual(
            sut.pendingLeaveConfirmation, .deleteHousehold(householdID: household.id),
            "a tela achava que havia outros (ou o outro admin saiu no mesmo instante); o servidor pede a confirmação de apagar"
        )
        XCTAssertNil(sut.actionErrorMessage)
        XCTAssertEqual(sessionStore.state, .inHousehold)
    }

    /// A confirmação já foi enviada e o servidor ainda pede confirmação: a casa em tela não é
    /// mais a da pessoa, ou o corpo se perdeu no caminho. Reabrir o diálogo seria um ciclo sem
    /// saída; o app recarrega e mostra o erro.
    func testServerRefusingSentConfirmationShowsErrorInsteadOfReopeningDialog() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]),
            deleteMembership: .apiError(.householdDeletionNotConfirmed, status: 409)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.confirmLeave(.deleteHousehold(householdID: household.id))

        XCTAssertNil(sut.pendingLeaveConfirmation, "o diálogo não reabre")
        XCTAssertEqual(sut.actionErrorMessage, FMCopy.householdDeleteErrorMessage)
        XCTAssertEqual(sessionStore.state, .inHousehold)
        XCTAssertEqual(clearer.clearCount, 0)
        let bodies = await transport.deleteMembershipBodies
        XCTAssertEqual(bodies.count, 1, "nenhuma nova tentativa sozinha")
    }

    /// 403 na saída: a casa já não existe para esta pessoa (outro aparelho dela a apagou).
    /// O app reconfirma a sessão e vai para a tela sem casa, em vez de ficar numa casa que
    /// não existe recebendo 403 a cada tentativa.
    func testForbiddenWhileLeavingRechecksSessionAndLeavesHousehold() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]),
            deleteMembership: .apiError(.forbidden, status: 403)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()
        await transport.setHouseholdResponse(.noHousehold)

        await sut.confirmLeave(.deleteHousehold(householdID: household.id))

        XCTAssertEqual(sessionStore.state, .needsHousehold, "o 403 confirmado leva à tela sem casa")
        XCTAssertNil(sessionStore.household)
        XCTAssertEqual(clearer.clearCount, 1, "os lembretes da casa que sumiu saem do aparelho")
        XCTAssertNil(sut.actionErrorMessage)
    }

    func testStorageFailureWhileDeletingShowsRetryMessageAndKeepsHousehold() async {
        let me = makeMember(name: "Eu", role: .admin, isSelf: true)
        let household = HouseholdDTO(id: UUID(), name: "Casa", memberCount: 1, myRole: .admin)
        let transport = HouseholdStubTransport(
            household: .household(household), members: .members([me]),
            deleteMembership: .apiError(.internalError, status: 503)
        )
        let client = APIClient(transport: transport, baseURL: url())
        let clearer = FakeAccountNotificationClearer()
        let sessionStore = SessionStore(apiClient: client, notificationClearer: clearer)
        await sessionStore.refreshHouseholdState()
        let sut = HouseholdViewModel(apiClient: client, sessionStore: sessionStore)
        await sut.load()

        await sut.confirmLeave(.deleteHousehold(householdID: household.id))

        XCTAssertEqual(sut.actionErrorMessage, FMCopy.householdDeleteErrorMessage)
        XCTAssertEqual(sessionStore.state, .inHousehold)
        XCTAssertEqual(clearer.clearCount, 0, "a casa continua: nada é limpo")
    }
}
