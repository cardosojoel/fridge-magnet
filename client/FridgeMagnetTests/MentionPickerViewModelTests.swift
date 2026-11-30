import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Transporte falso só da lista de membros do seletor de menção — dono deste arquivo, sem
/// estado compartilhado com os stubs de outros arquivos de teste. Cada `GET .../members`
/// consome a próxima resposta programada; com `holdMembers()`, o pedido fica parado até
/// `releaseMembers()`, para o teste observar a folha ainda carregando.
private actor MentionPickerStubTransport: APIClientTransport {
    enum Response {
        case members([MemberDTO])
        case serverError
    }

    private var responses: [Response]
    private var holdsMembers = false
    private var heldMembers: CheckedContinuation<Void, Never>?
    private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []
    private var arrivals = 0

    init(responses: [Response]) {
        self.responses = responses
    }

    func holdMembers() {
        holdsMembers = true
    }

    /// Volta quando um `GET .../members` chegou ao transporte (e está sendo segurado).
    func waitForMembersArrival() async {
        guard arrivals == 0 else { return }
        await withCheckedContinuation { arrivalWaiters.append($0) }
    }

    func releaseMembers() {
        holdsMembers = false
        heldMembers?.resume()
        heldMembers = nil
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        guard request.httpMethod == "GET", url.path.hasSuffix("/members") else {
            fatalError("rota não esperada no teste: \(request.httpMethod ?? "?") \(url.path)")
        }
        arrivals += 1
        let waiters = arrivalWaiters
        arrivalWaiters = []
        waiters.forEach { $0.resume() }
        if holdsMembers {
            await withCheckedContinuation { heldMembers = $0 }
        }
        let response = responses.isEmpty ? Response.serverError : responses.removeFirst()
        switch response {
        case .members(let dtos):
            let data = try ServerWire.encoder.encode(dtos)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .serverError:
            return (Data(), HTTPURLResponse(url: url, statusCode: 500, httpVersion: nil, headerFields: nil)!)
        }
    }
}

/// Achado B20 (último caminho do A11): tocar em "Concluir" com a lista de membros ainda
/// carregando ou em erro devolvia uma lista vazia, e o compose apagava as marcações que já
/// existiam. A folha só confirma com a lista carregada.
@MainActor
final class MentionPickerViewModelTests: XCTestCase {
    private func url() -> URL { URL(string: "http://test.local")! }

    private func makeMember(name: String, isSelf: Bool = false) -> MemberDTO {
        MemberDTO(id: UUID(), userID: UUID(), displayName: name, role: .adulto, joinedAt: Date(), isSelf: isSelf)
    }

    func testCannotConfirmWhileMembersAreStillLoading() async {
        let ana = makeMember(name: "Ana")
        let bia = makeMember(name: "Bia")
        let transport = MentionPickerStubTransport(responses: [.members([ana, bia])])
        await transport.holdMembers()
        let sut = MentionPickerViewModel(
            apiClient: APIClient(transport: transport, baseURL: url()),
            initiallySelected: [ana.userID, bia.userID]
        )

        let loading = Task { await sut.load() }
        await transport.waitForMembersArrival()

        guard case .loading = sut.state else {
            return XCTFail("a lista ainda devia estar carregando, veio \(sut.state)")
        }
        XCTAssertFalse(sut.canConfirm, "confirmar com a lista carregando devolveria nenhuma marcação e apagaria as que já existiam")

        await transport.releaseMembers()
        await loading.value
        XCTAssertTrue(sut.canConfirm)
    }

    func testCannotConfirmWhenMembersFailedToLoad() async {
        let ana = makeMember(name: "Ana")
        let transport = MentionPickerStubTransport(responses: [.serverError])
        let sut = MentionPickerViewModel(
            apiClient: APIClient(transport: transport, baseURL: url()),
            initiallySelected: [ana.userID]
        )

        await sut.load()

        guard case .error(_, let lastGood) = sut.state else {
            return XCTFail("a carga devia ter falhado, veio \(sut.state)")
        }
        XCTAssertNil(lastGood)
        XCTAssertFalse(sut.canConfirm, "confirmar com a lista em erro devolveria nenhuma marcação e apagaria as que já existiam")
    }

    func testCannotConfirmWhenReloadFailsEvenWithTheLastGoodListOnScreen() async {
        let ana = makeMember(name: "Ana")
        let transport = MentionPickerStubTransport(responses: [.members([ana]), .serverError])
        let sut = MentionPickerViewModel(
            apiClient: APIClient(transport: transport, baseURL: url()),
            initiallySelected: [ana.userID]
        )

        await sut.load()
        XCTAssertTrue(sut.canConfirm)
        await sut.load()

        guard case .error(_, let lastGood) = sut.state else {
            return XCTFail("a segunda carga devia ter falhado, veio \(sut.state)")
        }
        XCTAssertEqual(lastGood?.map(\.userID), [ana.userID], "a última lista boa continua na tela")
        XCTAssertFalse(sut.canConfirm, "com a lista em erro, a seleção não resolve nomes e a confirmação sairia vazia")
    }

    func testLoadedListConfirmsTheSelectionInSelectionOrder() async {
        let ana = makeMember(name: "Ana")
        let bia = makeMember(name: "Bia")
        let caio = makeMember(name: "Caio", isSelf: true)
        let transport = MentionPickerStubTransport(responses: [.members([ana, bia, caio])])
        let sut = MentionPickerViewModel(
            apiClient: APIClient(transport: transport, baseURL: url()),
            initiallySelected: [caio.userID]
        )

        await sut.load()
        sut.toggle(bia)
        sut.toggle(ana)

        XCTAssertTrue(sut.canConfirm)
        XCTAssertEqual(sut.selectedMentions.map(\.userID), [caio.userID, bia.userID, ana.userID])
        XCTAssertEqual(sut.selectedMentions.map(\.displayName), ["Caio", "Bia", "Ana"])
    }
}
