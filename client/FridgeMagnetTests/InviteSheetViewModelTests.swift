import XCTest
import FridgeMagnetShared
@testable import FridgeMagnet

/// Transporte falso da folha de convite — dono deste arquivo, mesmo padrão de
/// `HouseholdViewModelTests`. Simula o servidor pelo comportamento: `DELETE` bem-sucedido
/// esvazia a lista de convites vivos; `createStatus` diferente de 201 simula a criação que
/// falha depois de a revogação já ter sido confirmada.
private actor InviteStubTransport: APIClientTransport {
    private var liveInvites: [InviteDTO]
    private let createdInvite: InviteDTO
    private let revokeStatus: Int
    private let createStatus: Int
    private(set) var calls: [String] = []

    init(liveInvites: [InviteDTO], createdInvite: InviteDTO, revokeStatus: Int = 204, createStatus: Int = 201) {
        self.liveInvites = liveInvites
        self.createdInvite = createdInvite
        self.revokeStatus = revokeStatus
        self.createStatus = createStatus
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        let method = request.httpMethod ?? "GET"
        calls.append("\(method) \(url.path)")
        guard url.path.hasSuffix("/households/current/invites") else {
            fatalError("rota não esperada no teste: \(method) \(url.path)")
        }
        switch method {
        case "GET":
            return (try ServerWire.encoder.encode(liveInvites), Self.response(url, 200))
        case "POST":
            guard createStatus == 201 else { return (Data(), Self.response(url, createStatus)) }
            return (try ServerWire.encoder.encode(createdInvite), Self.response(url, 201))
        case "DELETE":
            if revokeStatus == 204 { liveInvites = [] }
            return (Data(), Self.response(url, revokeStatus))
        default:
            fatalError("método não esperado no teste: \(method)")
        }
    }

    private static func response(_ url: URL, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

@MainActor
final class InviteSheetViewModelTests: XCTestCase {
    private let baseURL = URL(string: "http://test.local")!
    private let invitesPath = "/api/v1/households/current/invites"

    private func invite(_ code: String) -> InviteDTO {
        InviteDTO(code: code, url: "fridgemagnet://join/\(code)", expiresAt: Date().addingTimeInterval(86_400))
    }

    private func shownCode(_ viewModel: InviteSheetViewModel) -> String? {
        if case .loaded(let invite) = viewModel.state { return invite.code }
        return nil
    }

    func testWithoutLiveInviteGeneratesANewOne() async {
        let transport = InviteStubTransport(liveInvites: [], createdInvite: invite("NOVO23"))
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))

        await viewModel.loadOrCreateInvite()

        XCTAssertEqual(shownCode(viewModel), "NOVO23")
        let calls = await transport.calls
        XCTAssertEqual(calls, ["GET \(invitesPath)", "POST \(invitesPath)"])
    }

    func testWithLiveInviteShowsItWithoutCreating() async {
        let transport = InviteStubTransport(liveInvites: [invite("VIVO45")], createdInvite: invite("NOVO23"))
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))

        await viewModel.loadOrCreateInvite()

        XCTAssertEqual(shownCode(viewModel), "VIVO45")
        let calls = await transport.calls
        XCTAssertEqual(calls, ["GET \(invitesPath)"])
    }

    func testReplaceInviteRevokesThenCreates() async {
        let transport = InviteStubTransport(liveInvites: [invite("VIVO45")], createdInvite: invite("NOVO23"))
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))
        await viewModel.loadOrCreateInvite()

        await viewModel.replaceInvite()

        XCTAssertEqual(shownCode(viewModel), "NOVO23")
        let calls = await transport.calls
        XCTAssertEqual(calls, ["GET \(invitesPath)", "DELETE \(invitesPath)", "POST \(invitesPath)"])
    }

    func testReplaceInviteFailureShowsErrorAndNeverCreates() async {
        let transport = InviteStubTransport(
            liveInvites: [invite("VIVO45")], createdInvite: invite("NOVO23"), revokeStatus: 403
        )
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))

        await viewModel.replaceInvite()

        guard case .error(let message) = viewModel.state else {
            return XCTFail("esperava erro depois de a revogação ser recusada")
        }
        XCTAssertEqual(message, FMCopy.inviteSheetReplaceErrorMessage)
        let calls = await transport.calls
        XCTAssertEqual(calls, ["DELETE \(invitesPath)"], "sem revogar, não cria código novo")
    }

    /// A revogação foi confirmada (204) e a criação falhou (500): os códigos antigos já
    /// caíram. A folha não pode dizer "não foi possível trocar", senão o admin continua
    /// mandando um código morto; diz que não gerou o convite, e "Tentar de novo" gera um.
    func testReplaceInviteFailingAfterRevokeSaysTheInviteWasNotGenerated() async {
        let transport = InviteStubTransport(
            liveInvites: [invite("VIVO45")], createdInvite: invite("NOVO23"), createStatus: 500
        )
        let viewModel = InviteSheetViewModel(apiClient: APIClient(transport: transport, baseURL: baseURL))

        await viewModel.replaceInvite()

        guard case .error(let message) = viewModel.state else {
            return XCTFail("esperava erro depois de a criação falhar")
        }
        XCTAssertEqual(message, FMCopy.inviteSheetLoadErrorMessage)
        XCTAssertNotEqual(message, FMCopy.inviteSheetReplaceErrorMessage, "os códigos antigos já caíram")
        let calls = await transport.calls
        XCTAssertEqual(calls, ["DELETE \(invitesPath)", "POST \(invitesPath)"])
    }
}
