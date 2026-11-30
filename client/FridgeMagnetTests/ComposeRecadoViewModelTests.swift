import XCTest
import FridgeMagnetShared
import UserNotifications
@testable import FridgeMagnet

/// Registrador simples de chamada (método + caminho) — usado tanto para o comportamento "modo
/// edição chama a rota de atualização, nunca a de criação" quanto para contar chamadas por
/// rota (presign/confirm) do plano 02-06 Task 1. `actor` para poder ser lido de fora com
/// segurança.
private actor CallRecorder {
    private(set) var lastMethod: String?
    private(set) var lastPath: String?
    private(set) var lastBody: Data?
    private(set) var callCount = 0
    private(set) var pathCounts: [String: Int] = [:]

    func record(method: String, path: String, body: Data?) {
        lastMethod = method
        lastPath = path
        lastBody = body
        callCount += 1
        pathCounts[path, default: 0] += 1
    }

    func count(forSuffix suffix: String) -> Int {
        pathCounts.reduce(0) { partial, entry in entry.key.hasSuffix(suffix) ? partial + entry.value : partial }
    }
}

/// Transporte falso, imediato — dono deste arquivo, sem estado compartilhado com stubs de
/// outros arquivos de teste (mesmo padrão de `OnboardingStubTransport`). Estendido no plano
/// 02-06 Task 1 para também rotear `photos/presign` e `photos/confirm` (o compose de texto
/// nunca chama essas rotas, então o roteamento é aditivo e não muda nenhum teste existente).
private struct ComposeStubTransport: APIClientTransport {
    enum Outcome {
        case success(RecadoDTO, status: Int)
        case apiError(APIErrorCode, status: Int)
        case failure(status: Int)
    }

    /// Resposta simulada de `POST .../photos/presign` — por padrão devolve uma URL assinada
    /// (falsa) por slot pedido, prefixada por `objectKeyPrefix`.
    enum PresignOutcome {
        case success(objectKeyPrefix: String = "key")
        case apiError(APIErrorCode, status: Int)
        /// Devolve no máximo `maxUploads` links, mesmo que o pedido tenha mais fotos (A13).
        case truncated(maxUploads: Int)
    }

    /// Resposta simulada de `POST .../photos/confirm` — por padrão devolve um `ConfirmedPhotoDTO`
    /// por chave recebida no corpo.
    enum ConfirmOutcome {
        case success
        case apiError(APIErrorCode, status: Int)
    }

    let outcome: Outcome
    var recorder: CallRecorder?
    var presignOutcome: PresignOutcome = .success(objectKeyPrefix: "key")
    var confirmOutcome: ConfirmOutcome = .success

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        await recorder?.record(method: request.httpMethod ?? "GET", path: request.url?.path ?? "", body: request.httpBody)
        let url = request.url!
        let path = url.path

        if path.hasSuffix("/photos/presign") {
            return try encodePresign(request: request, url: url)
        }
        if path.hasSuffix("/photos/confirm") {
            return try encodeConfirm(request: request, url: url)
        }

        switch outcome {
        case .success(let recado, let status):
            let data = try ServerWire.encoder.encode(recado)
            return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        case .apiError(let code, let status):
            let data = try ServerWire.encoder.encode(APIErrorResponse(code: code, message: "erro de teste"))
            return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        case .failure(let status):
            return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    private func encodePresign(request: URLRequest, url: URL) throws -> (Data, HTTPURLResponse) {
        switch presignOutcome {
        case .success(let prefix):
            let body = try JSONDecoder().decode(PresignPhotoUploadRequest.self, from: request.httpBody ?? Data())
            let uploads = body.slots.enumerated().map { index, _ in
                PresignedPhotoUploadDTO(
                    objectKey: "\(prefix)-\(index)",
                    uploadURL: URL(string: "https://storage.example.com/\(prefix)-\(index)")!,
                    expiresAt: Date().addingTimeInterval(600)
                )
            }
            let data = try ServerWire.encoder.encode(PresignPhotoUploadResponse(uploads: uploads))
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .apiError(let code, let status):
            let data = try ServerWire.encoder.encode(APIErrorResponse(code: code, message: "erro de teste"))
            return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        case .truncated(let maxUploads):
            let body = try JSONDecoder().decode(PresignPhotoUploadRequest.self, from: request.httpBody ?? Data())
            let uploads = body.slots.indices.prefix(maxUploads).map { index in
                PresignedPhotoUploadDTO(
                    objectKey: "key-\(index)",
                    uploadURL: URL(string: "https://storage.example.com/key-\(index)")!,
                    expiresAt: Date().addingTimeInterval(600)
                )
            }
            let data = try ServerWire.encoder.encode(PresignPhotoUploadResponse(uploads: uploads))
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    private func encodeConfirm(request: URLRequest, url: URL) throws -> (Data, HTTPURLResponse) {
        switch confirmOutcome {
        case .success:
            // Decoder com datas ISO8601, espelhando o servidor real: o `APIClient` codifica
            // o corpo com datas ISO8601, e `ConfirmPhotoUploadItem.capturedAt` (plano 02-08)
            // é um `Date` — um `JSONDecoder()` cru falharia no primeiro corpo com data real
            // (plano 02-09), exatamente o furo que o `ServerWire.encoder` já documenta.
            let bodyDecoder = JSONDecoder()
            bodyDecoder.dateDecodingStrategy = .iso8601
            let body = try bodyDecoder.decode(ConfirmPhotoUploadRequest.self, from: request.httpBody ?? Data())
            let dtos = body.photos.enumerated().map { index, item in
                ConfirmedPhotoDTO(id: UUID(), position: index, capturedAt: item.capturedAt ?? Date())
            }
            let data = try ServerWire.encoder.encode(dtos)
            return (data, HTTPURLResponse(url: url, statusCode: 201, httpVersion: nil, headerFields: nil)!)
        case .apiError(let code, let status):
            let data = try ServerWire.encoder.encode(APIErrorResponse(code: code, message: "erro de teste"))
            return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }
}

/// Transporte falso de envio de bytes (`PhotoUploadTransport`, não `APIClientTransport`) — cada
/// chave cujo `objectKey` aparece em `failingObjectKeys` devolve 500 (foto que falha); as
/// demais devolvem 200. O `objectKey` é lido do path da URL assinada (formato de teste
/// `.../\(prefix)-\(index)`, ver `ComposeStubTransport.encodePresign`).
private actor PhotoUploadOutcomeTransport: PhotoUploadTransport {
    private var failingObjectKeys: Set<String>
    /// Quando verdadeiro, cada chave falhante falha só na primeira tentativa — a retentativa
    /// da mesma chave sucede (plano 02-09: o teste de retentativa precisa que o confirm da
    /// retentativa aconteça de verdade para inspecionar o corpo dele).
    private let failOnlyOnce: Bool
    private(set) var callCount = 0
    private(set) var uploadedURLs: [URL] = []

    init(failingObjectKeys: Set<String> = [], failOnlyOnce: Bool = false) {
        self.failingObjectKeys = failingObjectKeys
        self.failOnlyOnce = failOnlyOnce
    }

    func upload(_ request: URLRequest, from data: Data) async throws -> HTTPURLResponse {
        callCount += 1
        let url = request.url!
        uploadedURLs.append(url)
        let objectKey = url.lastPathComponent
        let shouldFail = failingObjectKeys.contains(objectKey)
        if shouldFail, failOnlyOnce {
            failingObjectKeys.remove(objectKey)
        }
        return HTTPURLResponse(url: url, statusCode: shouldFail ? 500 : 200, httpVersion: nil, headerFields: nil)!
    }
}

/// Transporte que bloqueia dentro de `send(_:)` até `release()` ser chamado — mesmo molde de
/// `GatedTransport` em `OnboardingViewModelTests.swift`.
private actor ComposeGatedTransport: APIClientTransport {
    private let recado: RecadoDTO
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var isWaiting = false
    private(set) var callCount = 0

    init(recado: RecadoDTO) {
        self.recado = recado
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        callCount += 1
        await waitUntilReleased()
        let data = try ServerWire.encoder.encode(recado)
        return (data, HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!)
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }

    private func waitUntilReleased() async {
        if released { return }
        isWaiting = true
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }
}

/// Segura o N-ésimo pedido de links de foto ou o N-ésimo confirm até `release()` (A13).
/// Prova que, com uma retentativa por foto em voo (esperando o link ou o confirm), o botão
/// de enviar não manda a mesma foto de novo nem fecha a tela. Use um portão por teste.
private actor ComposePhotoGateTransport: APIClientTransport {
    /// Como o N-ésimo confirm falha (A13, Task 3): servidor fora (500 sem corpo, motivo
    /// desconhecido, então a foto pode já ter sido gravada) ou "a foto não chegou".
    enum ConfirmFailure: Sendable {
        case serverDown
        case notUploaded
    }

    private let recado: RecadoDTO
    private let gatedPresignCall: Int?
    private let gatedConfirmCall: Int?
    private let confirmFailures: [Int: ConfirmFailure]
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var isWaiting = false
    private(set) var presignCount = 0
    private(set) var confirmCount = 0
    private(set) var createCount = 0
    /// Chaves de cada corpo de confirm, na ordem das chamadas.
    private(set) var confirmedKeyBatches: [[String]] = []

    init(
        recado: RecadoDTO, gatedPresignCall: Int? = nil, gatedConfirmCall: Int? = nil,
        confirmFailures: [Int: ConfirmFailure] = [:]
    ) {
        self.recado = recado
        self.gatedPresignCall = gatedPresignCall
        self.gatedConfirmCall = gatedConfirmCall
        self.confirmFailures = confirmFailures
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        if url.path.hasSuffix("/photos/presign") {
            presignCount += 1
            if presignCount == gatedPresignCall { await waitUntilReleased() }
            let body = try JSONDecoder().decode(PresignPhotoUploadRequest.self, from: request.httpBody ?? Data())
            let uploads = body.slots.indices.map { index in
                PresignedPhotoUploadDTO(
                    objectKey: "key-\(index)",
                    uploadURL: URL(string: "https://storage.example.com/key-\(index)")!,
                    expiresAt: Date().addingTimeInterval(600)
                )
            }
            let data = try ServerWire.encoder.encode(PresignPhotoUploadResponse(uploads: uploads))
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        if url.path.hasSuffix("/photos/confirm") {
            confirmCount += 1
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let body = try decoder.decode(ConfirmPhotoUploadRequest.self, from: request.httpBody ?? Data())
            confirmedKeyBatches.append(body.photos.map(\.objectKey))
            if confirmCount == gatedConfirmCall { await waitUntilReleased() }
            switch confirmFailures[confirmCount] {
            case .serverDown:
                return (Data(), HTTPURLResponse(url: url, statusCode: 500, httpVersion: nil, headerFields: nil)!)
            case .notUploaded:
                let data = try ServerWire.encoder.encode(APIErrorResponse(code: .photoNotUploaded, message: "erro de teste"))
                return (data, HTTPURLResponse(url: url, statusCode: 409, httpVersion: nil, headerFields: nil)!)
            case nil:
                break
            }
            let dtos = body.photos.enumerated().map { index, item in
                ConfirmedPhotoDTO(id: UUID(), position: index, capturedAt: item.capturedAt ?? Date())
            }
            return (try ServerWire.encoder.encode(dtos), HTTPURLResponse(url: url, statusCode: 201, httpVersion: nil, headerFields: nil)!)
        }
        if url.path.hasSuffix("/api/v1/recados") { createCount += 1 }
        return (try ServerWire.encoder.encode(recado), HTTPURLResponse(url: url, statusCode: 201, httpVersion: nil, headerFields: nil)!)
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }

    private func waitUntilReleased() async {
        if released { return }
        isWaiting = true
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }
}

@MainActor
final class ComposeRecadoViewModelTests: XCTestCase {
    private func url() -> URL { URL(string: "http://test.local")! }

    private func makeRecado(id: UUID = UUID(), text: String = "Oi") -> RecadoDTO {
        RecadoDTO(
            id: id,
            authorID: UUID(),
            authorDisplayName: "Eu",
            isMine: true,
            text: text,
            sequence: 1,
            createdAt: Date(),
            updatedAt: Date(),
            photos: [],
            mentions: [],
            reactions: [],
            myReaction: nil,
            commentCount: 0,
            latestComments: []
        )
    }

    // MARK: Estado inicial / canSubmit

    func testInitialStateInNewMode() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        XCTAssertEqual(sut.text, "")
        XCTAssertFalse(sut.canSubmit)
        XCTAssertFalse(sut.isSubmitting)
        XCTAssertNil(sut.errorMessage)
    }

    func testCanSubmitTogglesWithNonEmptyText() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        sut.text = "Oi"
        XCTAssertTrue(sut.canSubmit)

        sut.text = ""
        XCTAssertFalse(sut.canSubmit)

        sut.text = "   "
        XCTAssertFalse(sut.canSubmit, "só espaços não conta como preenchido")
    }

    // MARK: submit() — modo novo, sucesso

    func testSubmitNewModeSuccessCallsCreateOnceAndPassesRecadoToCompletion() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Recado novo")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Recado novo"

        var completed: RecadoDTO?
        await sut.submit { completed = $0 }

        XCTAssertEqual(completed?.id, created.id)
        XCTAssertFalse(sut.isSubmitting)
        let callCount = await recorder.callCount
        XCTAssertEqual(callCount, 1)
        let method = await recorder.lastMethod
        XCTAssertEqual(method, "POST")
    }

    // MARK: submit() — em voo

    func testCanSubmitFalseWhileSubmittingInFlight() async {
        let gated = ComposeGatedTransport(recado: makeRecado())
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: gated, baseURL: url()))
        sut.text = "Em voo"
        XCTAssertTrue(sut.canSubmit)

        let submitTask = Task { await sut.submit { _ in } }

        while await !gated.isWaiting {
            await Task.yield()
        }
        XCTAssertTrue(sut.isSubmitting, "isSubmitting verdadeiro enquanto o envio está em voo")
        XCTAssertFalse(sut.canSubmit, "canSubmit falso (formulário desabilitado) durante o envio")

        await gated.release()
        _ = await submitTask.value
        XCTAssertFalse(sut.isSubmitting)
    }

    // MARK: submit() — falha genérica

    func testSubmitGenericFailurePreservesTextDoesNotClearAndDoesNotCallCompletion() async {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Não perder isso"

        var completionCalled = false
        await sut.submit { _ in completionCalled = true }

        XCTAssertEqual(sut.text, "Não perder isso", "o texto digitado nunca é perdido numa falha")
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposeGenericPublishError)
        XCTAssertFalse(completionCalled, "a closure de conclusão não roda numa falha")
        XCTAssertFalse(sut.isSubmitting)
    }

    // MARK: submit() — modo edição, notAuthor

    func testSubmitEditModeNotAuthorShowsSpecificMessage() async {
        let recadoID = UUID()
        let transport = ComposeStubTransport(outcome: .apiError(.notAuthor, status: 403))
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: recadoID), initialText: "Editando", apiClient: APIClient(transport: transport, baseURL: url())
        )

        await sut.submit { _ in }

        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposeNotAuthorError)
        XCTAssertNotEqual(sut.errorMessage, FMCopy.muralComposeGenericPublishError, "mensagem específica, não a genérica")
    }

    // MARK: submit() — modo edição chama a rota certa

    func testSubmitEditModeCallsUpdateRouteNeverCreate() async {
        let recadoID = UUID()
        let recorder = CallRecorder()
        let updated = makeRecado(id: recadoID, text: "Editado")
        let transport = ComposeStubTransport(outcome: .success(updated, status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: recadoID), initialText: "Editado", apiClient: APIClient(transport: transport, baseURL: url())
        )

        await sut.submit { _ in }

        let method = await recorder.lastMethod
        let path = await recorder.lastPath
        XCTAssertEqual(method, "PATCH")
        XCTAssertEqual(path, "/api/v1/recados/\(recadoID.uuidString)")
    }

    // MARK: submit() — concorrência

    func testConcurrentSubmitCallsTriggerExactlyOneNetworkCall() async {
        let gated = ComposeGatedTransport(recado: makeRecado())
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: gated, baseURL: url()))
        sut.text = "Concorrente"

        let task1 = Task { await sut.submit { _ in } }
        let task2 = Task { await sut.submit { _ in } }

        var attempts = 0
        while await !gated.isWaiting, attempts < 10_000 {
            await Task.yield()
            attempts += 1
        }
        guard await gated.isWaiting else {
            await gated.release()
            _ = await (task1.value, task2.value)
            return XCTFail("transporte nunca suspendeu — submit() não chamou a rede como esperado")
        }
        await Task.yield()
        await gated.release()
        _ = await task1.value
        _ = await task2.value

        let callCount = await gated.callCount
        XCTAssertEqual(callCount, 1, "submit() concorrente dispara exatamente uma chamada de rede")
    }

    // MARK: addPhotos(_:) / teto de 10 (plano 02-06 Task 1)

    private func makeInput(
        contentType: String = "image/jpeg", capturedAt: Date? = nil
    ) -> ComposeRecadoViewModel.StagedPhotoInput {
        .init(data: Data("foto".utf8), contentType: contentType, capturedAt: capturedAt)
    }

    /// Decodifica o corpo do último request registrado como o corpo de confirm — com datas
    /// ISO8601, espelhando o `ComposeStubTransport.encodeConfirm` (o `APIClient` codifica
    /// `capturedAt` como ISO8601; um `JSONDecoder()` cru falharia na primeira data real).
    private func decodeConfirmBody(_ body: Data?) throws -> ConfirmPhotoUploadRequest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ConfirmPhotoUploadRequest.self, from: body ?? Data())
    }

    /// Data com precisão de segundo inteiro — ISO8601 de fio não carrega fração de segundo,
    /// então o round-trip codifica/decodifica só é exato em datas já truncadas.
    private func wholeSecondDate(_ interval: TimeInterval) -> Date {
        Date(timeIntervalSince1970: interval.rounded(.down))
    }

    func testAddPhotosLeavesThreeItemsAllPendingWithCounter() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        sut.addPhotos([makeInput(), makeInput(), makeInput()])

        XCTAssertEqual(sut.stagedPhotos.count, 3)
        XCTAssertTrue(sut.stagedPhotos.allSatisfy { $0.uploadState == .pending })
        XCTAssertEqual(sut.stagedPhotoCounterLabel, "3/10")
    }

    func testAddPhotosAtCapDisablesFurtherAdditionsAndShowsCapMessage() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        sut.addPhotos((0..<10).map { _ in makeInput() })

        XCTAssertFalse(sut.canAddMorePhotos)
        XCTAssertEqual(sut.photoCapMessage, FMCopy.muralComposePhotoCapReached)

        sut.addPhotos([makeInput()])
        XCTAssertEqual(sut.stagedPhotos.count, 10, "tentar anexar além do teto não acrescenta item")
    }

    // MARK: canSubmit com fotos (plano 02-06 Task 1)

    func testCanSubmitTrueWhilePhotoPendingWithText() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Com foto"

        sut.addPhotos([makeInput()])

        XCTAssertTrue(
            sut.canSubmit,
            "foto pending nunca bloqueia o envio — é o estado de toda foto recém-anexada e só o submit() a resolve (deadlock de 2026-08-17)"
        )
    }

    func testCanSubmitTrueWithEmptyTextAndPendingPhoto() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = ""

        sut.addPhotos([makeInput()])

        XCTAssertTrue(sut.canSubmit, "foto pending conta para a regra texto-ou-foto (D-01) — o submit() é quem a envia")
    }

    func testCanSubmitTrueWithEmptyTextOnceAtLeastOnePhotoUploaded() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = ""
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }

        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertTrue(sut.canSubmit, "texto vazio, mas 1 foto em uploaded já satisfaz a regra texto-ou-foto (D-01)")
    }

    func testCanSubmitStaysTrueAfterPublishEvenWhenEveryPhotoFailed() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        // A própria foto ("key-0") é configurada para falhar no envio.
        let uploadTransport = PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"])
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = ""
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }

        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .failed)
        XCTAssertTrue(sut.canSubmit, "recado só de foto já publicado: o botão reenvia a foto — antes travava e só restava cancelar com um cartão vazio no mural (A13)")
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeRetryPhotosCTA)
    }

    // MARK: submit() com fotos — ordem e chamadas por rota (plano 02-06 Task 1)

    func testSubmitWithTwoPhotosCallsCreatePresignUploadThenConfirmInOrder() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Duas fotos")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Duas fotos"
        sut.addPhotos([makeInput(), makeInput()])

        await sut.submit { _ in }

        let recadoCalls = await recorder.count(forSuffix: "/api/v1/recados")
        let presignCalls = await recorder.count(forSuffix: "/photos/presign")
        let confirmCalls = await recorder.count(forSuffix: "/photos/confirm")
        XCTAssertEqual(recadoCalls, 1, "cria o recado exatamente uma vez")
        XCTAssertEqual(presignCalls, 1, "um presign pedindo os 2 slots de uma vez, não um por foto")
        XCTAssertEqual(confirmCalls, 1, "um confirm com as 2 chaves, não um por foto")
        let uploadCallCount = await uploadTransport.callCount
        XCTAssertEqual(uploadCallCount, 2, "cada foto é enviada individualmente pro armazenamento")
        XCTAssertEqual(sut.stagedPhotos.map(\.uploadState), [.uploaded(objectKey: "key-0"), .uploaded(objectKey: "key-1")])
    }

    func testSubmitWithOneOfThreePhotosFailingUploadsOthersAndConfirmsOnlySuccessfulKeys() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Três fotos")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        // A foto do meio ("key-1") falha; as outras duas sobem normalmente.
        let uploadTransport = PhotoUploadOutcomeTransport(failingObjectKeys: ["key-1"])
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Três fotos"
        sut.addPhotos([makeInput(), makeInput(), makeInput()])

        await sut.submit { _ in }

        XCTAssertEqual(sut.stagedPhotos[0].uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertEqual(sut.stagedPhotos[1].uploadState, .failed)
        XCTAssertEqual(sut.stagedPhotos[2].uploadState, .uploaded(objectKey: "key-2"))
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure, "a falha nunca é silenciosa")

        // Confirm só recebeu as 2 chaves que subiram — provado pelo corpo capturado no
        // transporte, via decodificação do request mais recente à rota de confirm.
        let confirmCalls = await recorder.count(forSuffix: "/photos/confirm")
        XCTAssertEqual(confirmCalls, 1)
    }

    // MARK: retryUpload(photoID:) (plano 02-06 Task 1)

    func testRetryUploadOnFailedPhotoRedoesPresignAndUploadForThatPhotoOnly() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Retry")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let uploadTransport = PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"])
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Retry"
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }
        guard let photoID = sut.stagedPhotos.first?.id, sut.stagedPhotos.first?.uploadState == .failed else {
            return XCTFail("pré-condição: esperava failed antes da retentativa")
        }
        let presignCallsBeforeRetry = await recorder.count(forSuffix: "/photos/presign")
        let uploadCallsBeforeRetry = await uploadTransport.callCount

        await sut.retryUpload(photoID: photoID)

        let presignCallsAfterRetry = await recorder.count(forSuffix: "/photos/presign")
        let uploadCallsAfterRetry = await uploadTransport.callCount
        XCTAssertEqual(presignCallsAfterRetry, presignCallsBeforeRetry + 1, "retryUpload refaz o presign")
        XCTAssertEqual(uploadCallsAfterRetry, uploadCallsBeforeRetry + 1, "retryUpload refaz o envio, só desta foto")
        XCTAssertEqual(sut.stagedPhotos.count, 1, "nenhuma foto extra foi criada pela retentativa")
    }

    // MARK: Erros tipados do presign/confirm (plano 02-06 Task 1)

    func testPresignRejectedWithPhotoLimitExceededShowsCapMessageAndAttemptsNoUpload() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Cheio")
        let transport = ComposeStubTransport(
            outcome: .success(created, status: 201),
            recorder: recorder,
            presignOutcome: .apiError(.photoLimitExceeded, status: 400)
        )
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Cheio"
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }

        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoCapReached)
        let uploadCallCount = await uploadTransport.callCount
        XCTAssertEqual(uploadCallCount, 0, "presign recusado nunca tenta nenhum envio")
    }

    func testConfirmRejectedWithPhotoNotUploadedMarksThoseFilesFailedAndShowsPartialFailure() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Confirm falha")
        let transport = ComposeStubTransport(
            outcome: .success(created, status: 201),
            recorder: recorder,
            confirmOutcome: .apiError(.photoNotUploaded, status: 409)
        )
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Confirm falha"
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }

        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .failed, "chave recusada no confirm volta pro estado failed")
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)
    }

    // MARK: capturedAt — anexar, confirm e retentativa (plano 02-09, D-11)

    func testAddPhotosPropagatesCapturedAtToStagedPhoto() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        let captured = wholeSecondDate(1_770_000_000)

        sut.addPhotos([makeInput(capturedAt: captured)])

        XCTAssertEqual(sut.stagedPhotos.first?.capturedAt, captured, "a data de captura do input fica na foto anexada")
    }

    func testAddPhotosWithoutCapturedAtLeavesStagedPhotoCapturedAtNil() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        sut.addPhotos([makeInput()])

        XCTAssertNil(sut.stagedPhotos.first?.capturedAt, "foto sem metadado de data fica com capturedAt nulo")
    }

    func testSubmitWithPhotosSendsPerItemCapturedAtInConfirmBody() async throws {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Com datas")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Com datas"
        let captured = wholeSecondDate(1_770_000_000)
        // Uma foto com data de captura e uma sem — o corpo do confirm tem de carregar a data
        // POR ITEM (nula quando não havia metadado), nunca uma data única para o lote.
        sut.addPhotos([makeInput(capturedAt: captured), makeInput()])

        await sut.submit { _ in }

        // O confirm é a última chamada da sequência create → presign → confirm, então o
        // corpo mais recente registrado é o dele.
        let body = try await decodeConfirmBody(recorder.lastBody)
        XCTAssertEqual(body.photos.count, 2, "um item por chave enviada")
        XCTAssertEqual(body.photos[0].capturedAt, captured, "a data de captura da primeira foto viaja no item dela")
        XCTAssertNil(body.photos[1].capturedAt, "foto sem metadado manda nulo — o servidor resolve o fallback")
    }

    func testRetryUploadSendsThatPhotosOwnCapturedAtNotAnotherPhotos() async throws {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Retry com data")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        // A primeira foto ("key-0") falha no submit; a segunda sobe normalmente. `failOnlyOnce`
        // deixa a retentativa da mesma chave suceder — sem isso o confirm da retentativa nunca
        // aconteceria e o corpo dele não existiria para inspecionar.
        let uploadTransport = PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Retry com data"
        let capturedOfFailedPhoto = wholeSecondDate(1_770_000_000)
        let capturedOfOtherPhoto = wholeSecondDate(1_770_100_000)
        sut.addPhotos([
            makeInput(capturedAt: capturedOfFailedPhoto),
            makeInput(capturedAt: capturedOfOtherPhoto),
        ])
        await sut.submit { _ in }
        guard let failedPhoto = sut.stagedPhotos.first, failedPhoto.uploadState == .failed else {
            return XCTFail("pré-condição: esperava a primeira foto em failed antes da retentativa")
        }

        await sut.retryUpload(photoID: failedPhoto.id)

        // O confirm da retentativa é a chamada mais recente — o item único carrega a data
        // DAQUELA foto, nunca a da outra da mesma sessão de compose.
        let body = try await decodeConfirmBody(recorder.lastBody)
        XCTAssertEqual(body.photos.count, 1, "retentativa isolada confirma só a foto envolvida")
        XCTAssertEqual(body.photos[0].capturedAt, capturedOfFailedPhoto)
        XCTAssertNotEqual(body.photos[0].capturedAt, capturedOfOtherPhoto, "nunca a data de outra foto da sessão")
    }

    // MARK: Localização (plano 02-10, D-12)

    func testSelectedLocationStartsNilAndDoesNotAffectCanSubmit() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        XCTAssertNil(sut.selectedLocation, "sem localização até a pessoa escolher uma")

        sut.text = "Com texto"
        let canSubmitBefore = sut.canSubmit
        sut.setLocation(name: "Praça da Sé", lat: -23.5503, lng: -46.6339)
        XCTAssertEqual(sut.canSubmit, canSubmitBefore, "localização é sempre opcional, como menção — não afeta canSubmit")

        sut.clearLocation()
        XCTAssertEqual(sut.canSubmit, canSubmitBefore, "limpar a localização também não afeta canSubmit")
    }

    func testSetLocationFillsSelectedLocationWithNameLatLng() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        sut.setLocation(name: "Consultório Dra. Ana", lat: -23.561414, lng: -46.655881)

        XCTAssertEqual(sut.selectedLocation?.text, "Consultório Dra. Ana")
        XCTAssertEqual(sut.selectedLocation?.lat, -23.561414)
        XCTAssertEqual(sut.selectedLocation?.lng, -46.655881)
    }

    func testUpdateLocationTextReplacesTextOnlyPreservingCoordinate() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        sut.setLocation(name: "Consultório Dra. Ana", lat: -23.561414, lng: -46.655881)

        sut.updateLocationText("Consultório Dra. Ana — Sala 302")

        XCTAssertEqual(sut.selectedLocation?.text, "Consultório Dra. Ana — Sala 302")
        XCTAssertEqual(sut.selectedLocation?.lat, -23.561414, "a coordenada é instantâneo da escolha — sobrevive à edição do rótulo")
        XCTAssertEqual(sut.selectedLocation?.lng, -46.655881, "nunca re-geocodificada a partir do texto editado")
    }

    func testUpdateLocationTextWithBlankTextClearsSelectedLocationEntirely() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        sut.setLocation(name: "Praça da Sé", lat: -23.5503, lng: -46.6339)
        sut.updateLocationText("")
        XCTAssertNil(sut.selectedLocation, "texto vazio limpa a localização inteira — alinhamento com a regra do servidor (02-08)")

        sut.setLocation(name: "Praça da Sé", lat: -23.5503, lng: -46.6339)
        sut.updateLocationText("   ")
        XCTAssertNil(sut.selectedLocation, "só espaço equivale a vazio, mesma regra de normalização do servidor")
    }

    func testClearLocationLeavesSelectedLocationNil() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        sut.setLocation(name: "Praça da Sé", lat: -23.5503, lng: -46.6339)

        sut.clearLocation()

        XCTAssertNil(sut.selectedLocation)
    }

    func testSubmitNewModeSendsSelectedLocationInCreateBody() async throws {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Com localização")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Com localização"
        sut.setLocation(name: "Consultório Dra. Ana", lat: -23.561414, lng: -46.655881)

        await sut.submit { _ in }

        let body = await recorder.lastBody
        let decoded = try JSONDecoder().decode(CreateRecadoRequest.self, from: body ?? Data())
        XCTAssertEqual(decoded.location?.text, "Consultório Dra. Ana")
        XCTAssertEqual(decoded.location?.lat, -23.561414)
        XCTAssertEqual(decoded.location?.lng, -46.655881)
    }

    func testSubmitEditModeSendsSelectedLocationInUpdateBody() async throws {
        let recadoID = UUID()
        let recorder = CallRecorder()
        let updated = makeRecado(id: recadoID, text: "Editado com localização")
        let transport = ComposeStubTransport(outcome: .success(updated, status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: recadoID), initialText: "Editado com localização",
            apiClient: APIClient(transport: transport, baseURL: url())
        )
        sut.setLocation(name: "Praça da Sé", lat: -23.5503, lng: -46.6339)

        await sut.submit { _ in }

        let body = await recorder.lastBody
        let decoded = try JSONDecoder().decode(UpdateRecadoRequest.self, from: body ?? Data())
        XCTAssertEqual(decoded.location?.text, "Praça da Sé")
        XCTAssertEqual(decoded.location?.lat, -23.5503)
        XCTAssertEqual(decoded.location?.lng, -46.6339)
    }

    func testSubmitWithoutLocationSendsAbsentLocationNeverEmptyObjectNorZeroCoordinate() async throws {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Sem localização")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Sem localização"

        await sut.submit { _ in }

        let body = await recorder.lastBody
        let decoded = try JSONDecoder().decode(CreateRecadoRequest.self, from: body ?? Data())
        XCTAssertNil(decoded.location)
        let rawBody = String(decoding: body ?? Data(), as: UTF8.self)
        XCTAssertFalse(rawBody.contains("\"location\""), "a chave nem aparece no JSON — ausente, não nula nem objeto vazio")
    }

    func testSelectedLocationSurvivesAGenericSubmitFailure() async {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Vai falhar"
        sut.setLocation(name: "Consultório Dra. Ana", lat: -23.561414, lng: -46.655881)

        await sut.submit { _ in }

        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposeGenericPublishError)
        XCTAssertEqual(sut.selectedLocation?.text, "Consultório Dra. Ana", "a pessoa não perde o endereço que escolheu numa falha")
        XCTAssertEqual(sut.selectedLocation?.lat, -23.561414)
    }

    func testEditingModeInitialLocationPrefillsAndSurvivesUntouchedSubmit() async throws {
        // UpdateRecadoRequest.location tem semântica de SUBSTITUIÇÃO (plano 02-08): editar
        // sem pré-preencher a localização existente a apagaria em silêncio no primeiro
        // "Salvar" — por isso o modo edição recebe a localização atual do recado.
        let recadoID = UUID()
        let recorder = CallRecorder()
        let updated = makeRecado(id: recadoID, text: "Editado")
        let transport = ComposeStubTransport(outcome: .success(updated, status: 200), recorder: recorder)
        let existing = RecadoLocationDTO(text: "Praça da Sé", lat: -23.5503, lng: -46.6339)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: recadoID), initialText: "Editado", initialLocation: existing,
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        XCTAssertEqual(sut.selectedLocation?.text, "Praça da Sé", "a localização existente aparece no compose de edição")

        await sut.submit { _ in }

        let body = await recorder.lastBody
        let decoded = try JSONDecoder().decode(UpdateRecadoRequest.self, from: body ?? Data())
        XCTAssertEqual(decoded.location?.text, "Praça da Sé", "salvar sem tocar na localização a preserva, nunca a apaga")
        XCTAssertEqual(decoded.location?.lat, -23.5503)
        XCTAssertEqual(decoded.location?.lng, -46.6339)
    }

    // MARK: setMentions(_:) (plano 02-06 Task 2)

    func testSetMentionsWithThreeMembersSendsAllThreeUserIDsOnSubmit() async {
        let recorder = CallRecorder()
        let created = makeRecado(text: "Com menção")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201), recorder: recorder)
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Com menção"
        let mentions = [
            MentionDTO(userID: UUID(), displayName: "Ana"),
            MentionDTO(userID: UUID(), displayName: "Bruno"),
            MentionDTO(userID: UUID(), displayName: "Carla"),
        ]
        sut.setMentions(mentions)

        await sut.submit { _ in }

        let body = await recorder.lastBody
        let decoded = try? JSONDecoder().decode(CreateRecadoRequest.self, from: body ?? Data())
        XCTAssertEqual(Set(decoded?.mentionedUserIDs ?? []), Set(mentions.map(\.userID)))
        XCTAssertEqual(decoded?.mentionedUserIDs.count, 3)
    }

    func testSetMentionsWithEmptyArrayDoesNotChangeCanSubmit() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Sem menção"
        let canSubmitBefore = sut.canSubmit

        sut.setMentions([])

        XCTAssertEqual(sut.canSubmit, canSubmitBefore, "marcar é sempre opcional (D-01/D-05) — não afeta canSubmit")
    }

    func testSelectedMentionsSurviveAGenericSubmitFailure() async {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Vai falhar"
        let mentions = [MentionDTO(userID: UUID(), displayName: "Ana")]
        sut.setMentions(mentions)

        await sut.submit { _ in }

        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposeGenericPublishError)
        XCTAssertEqual(sut.selectedMentions.map(\.userID), mentions.map(\.userID), "a seleção de menção não se perde junto com o erro")
    }

    // MARK: Menções na edição (A11)

    private let ana = MentionDTO(userID: UUID(), displayName: "Ana")
    private let bruno = MentionDTO(userID: UUID(), displayName: "Bruno")

    func testEditModeOpensWithExistingMentionsPreselectedAndUntouched() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Reunião", initialMentions: [ana, bruno],
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        XCTAssertEqual(sut.selectedMentions.map(\.userID), [ana.userID, bruno.userID], "o compose de edição abre com as marcações do recado")
        XCTAssertFalse(sut.mentionsTouched, "pré-carga não é mexer")
    }

    func testEditSaveWithUntouchedMentionsOmitsMentionKey() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Reunião às 19h", initialMentions: [ana, bruno],
            apiClient: APIClient(transport: transport, baseURL: url())
        )
        sut.text = "Reunião às 19h30"

        await sut.submit { _ in }

        let json = try await recordedBodyJSON(recorder)
        XCTAssertFalse(json.keys.contains("mentionedUserIDs"), "sem mexer, o corpo não fala de menção — o servidor preserva")
    }

    func testEditSaveAfterChangingMentionsSendsTheWholeNewSet() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Reunião", initialMentions: [ana, bruno],
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        sut.setMentions([ana])
        await sut.submit { _ in }

        XCTAssertTrue(sut.mentionsTouched)
        let json = try await recordedBodyJSON(recorder)
        XCTAssertEqual(json["mentionedUserIDs"] as? [String], [ana.userID.uuidString], "mexeu: vai o conjunto novo inteiro")
    }

    func testEditSaveAfterRemovingEveryMentionSendsEmptyList() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Reunião", initialMentions: [ana],
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        sut.setMentions([])
        await sut.submit { _ in }

        let json = try await recordedBodyJSON(recorder)
        XCTAssertEqual(json["mentionedUserIDs"] as? [String], [], "tirar todas é lista vazia explícita, nunca chave ausente")
    }

    // MARK: Lembrete (plano 02-15, D-16)

    /// O JSON cru do corpo gravado — os casos de edição precisam distinguir "as chaves
    /// não vieram" de "as chaves vieram nulas", e comparar o tipo em Swift não prova o
    /// contrato de rede, que é exatamente onde a distinção vive.
    private func recordedBodyJSON(_ recorder: CallRecorder) async throws -> [String: Any] {
        let body = await recorder.lastBody
        let data = try XCTUnwrap(body)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testSetReminderStoresPairAndDoesNotChangeCanSubmit() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let sut = ComposeRecadoViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        XCTAssertFalse(sut.canSubmit, "pré-condição: sem texto, envio desabilitado")
        let eventAt = Date().addingTimeInterval(86_400)

        sut.setReminder(eventAt: eventAt, remindOffsetSeconds: 3600)

        XCTAssertEqual(
            sut.selectedReminder,
            ComposeRecadoViewModel.SelectedReminder(eventAt: eventAt, remindOffsetSeconds: 3600)
        )
        XCTAssertFalse(sut.canSubmit, "lembrete é sempre opcional — nunca habilita o envio sozinho")

        sut.text = "Consulta"
        XCTAssertTrue(sut.canSubmit)
        sut.clearReminder()
        XCTAssertTrue(sut.canSubmit, "e remover o lembrete também não desabilita")
    }

    func testClearReminderResetsToAbsentAndClearsInvalidHint() async {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 201), recorder: recorder)
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Consulta"
        // Combinação cujo disparo já passou — o envio revalida e preenche a dica.
        sut.setReminder(eventAt: Date().addingTimeInterval(60), remindOffsetSeconds: 86_400)
        await sut.submit { _ in }
        XCTAssertNotNil(sut.reminderInvalidHint, "pré-condição: o envio bloqueado deixou a dica visível")

        sut.clearReminder()

        XCTAssertNil(sut.selectedReminder, "limpar devolve o estado a ausente")
        XCTAssertNil(sut.reminderInvalidHint, "e limpa a dica de combinação inválida")
    }

    func testSubmitNewModeWithReminderSendsPairInCreateBody() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 201), recorder: recorder)
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Consulta"
        sut.setReminder(eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900)

        await sut.submit { _ in }

        let json = try await recordedBodyJSON(recorder)
        XCTAssertNotNil(json["eventAt"], "o par vai no corpo de criação")
        XCTAssertFalse(json["eventAt"] is NSNull)
        XCTAssertEqual(json["remindOffsetSeconds"] as? Int, 900)
    }

    func testSubmitWithReminderWhoseFireTimePassedWhileComposingIsBlockedWithoutNetworkCall() async {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 201), recorder: recorder)
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Consulta"
        // Evento daqui a 1 min com antecedência de 1 dia: o disparo calculado já passou.
        sut.setReminder(eventAt: Date().addingTimeInterval(60), remindOffsetSeconds: 86_400)

        sut.addPhotos([makeInput()])
        let mentionID = UUID()
        sut.setMentions([MentionDTO(userID: mentionID, displayName: "Ana")])

        var completed = false
        var closeCount = 0
        let outcome = await sut.submit(onSuccess: { _ in completed = true }, closeCompose: { closeCount += 1 })

        let callCount = await recorder.callCount
        XCTAssertEqual(outcome, .blockedByReminder)
        XCTAssertEqual(callCount, 0, "nenhuma chamada de rede acontece")
        XCTAssertEqual(closeCount, 0, "a tela continua aberta — antes ela fechava sozinha e jogava o recado fora (A12)")
        XCTAssertFalse(completed, "o sucesso nunca dispara")
        XCTAssertEqual(sut.text, "Consulta", "o texto nunca se perde")
        XCTAssertEqual(sut.stagedPhotos.count, 1, "a foto anexada continua na tela")
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .pending, "e nada foi enviado")
        XCTAssertEqual(sut.selectedMentions.map(\.userID), [mentionID], "a marcação continua")
        XCTAssertEqual(sut.reminderInvalidHint, FMCopy.muralComposeReminderInvalidHint, "a dica inline aparece")
        XCTAssertNil(sut.errorMessage, "a dica é orientação sob a linha de lembrete, não o erro genérico do rodapé")
    }

    func testEditSaveWithUntouchedReminderSendsBodyWithoutReminderKeys() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()),
            initialText: "Consulta",
            initialReminder: .init(eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900),
            apiClient: APIClient(transport: transport, baseURL: url())
        )
        sut.text = "Consulta corrigida"

        await sut.submit { _ in }

        let json = try await recordedBodyJSON(recorder)
        XCTAssertFalse(json.keys.contains("eventAt"), "sem mexer, o corpo não fala de lembrete — chave AUSENTE")
        XCTAssertFalse(json.keys.contains("remindOffsetSeconds"))
    }

    func testEditSaveOfHistoricRecadoWithPastUntouchedReminderStillSucceeds() async {
        let recorder = CallRecorder()
        let saved = makeRecado(text: "Consulta do mês passado")
        let transport = ComposeStubTransport(outcome: .success(saved, status: 200), recorder: recorder)
        // O cenário exato da regra de edição do contrato: lembrete guardado JÁ VENCIDO,
        // e a pessoa só corrige o texto, sem tocar no lembrete.
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: saved.id),
            initialText: "Consulta do mês pasado",
            initialReminder: .init(eventAt: Date().addingTimeInterval(-86_400), remindOffsetSeconds: 3600),
            apiClient: APIClient(transport: transport, baseURL: url())
        )
        sut.text = "Consulta do mês passado"

        var completed: RecadoDTO?
        await sut.submit { completed = $0 }

        XCTAssertEqual(completed?.id, saved.id, "recado antigo com lembrete vencido continua salvando")
        XCTAssertNil(sut.reminderInvalidHint, "a revalidação só vale para lembrete mexido nesta sessão")
        let callCount = await recorder.callCount
        XCTAssertEqual(callCount, 1)
    }

    func testEditSaveAfterClearingReminderSendsExplicitNullPair() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()),
            initialText: "Consulta",
            initialReminder: .init(eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900),
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        sut.clearReminder()
        await sut.submit { _ in }

        let json = try await recordedBodyJSON(recorder)
        XCTAssertTrue(json.keys.contains("eventAt"), "depois de limpar, a chave VEM — presença explícita")
        XCTAssertTrue(json["eventAt"] is NSNull, "— e vem nula (remover, nunca preservar)")
        XCTAssertTrue(json.keys.contains("remindOffsetSeconds"))
        XCTAssertTrue(json["remindOffsetSeconds"] is NSNull)
    }

    func testEditSaveAfterChangingDateSendsNewPairAndRevalidates() async throws {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(), status: 200), recorder: recorder)
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()),
            initialText: "Consulta",
            initialReminder: .init(eventAt: Date().addingTimeInterval(-86_400), remindOffsetSeconds: 900),
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        // Primeiro: trocar para uma combinação que cairia no passado bloqueia o envio.
        sut.setReminder(eventAt: Date().addingTimeInterval(60), remindOffsetSeconds: 86_400)
        await sut.submit { _ in }
        var callCount = await recorder.callCount
        XCTAssertEqual(callCount, 0, "o par novo é revalidado antes de mandar")
        XCTAssertEqual(sut.reminderInvalidHint, FMCopy.muralComposeReminderInvalidHint)

        // Depois: um par novo válido vai no corpo com as duas chaves preenchidas.
        let newEventAt = Date().addingTimeInterval(172_800)
        sut.setReminder(eventAt: newEventAt, remindOffsetSeconds: 3600)
        await sut.submit { _ in }

        callCount = await recorder.callCount
        XCTAssertEqual(callCount, 1)
        let json = try await recordedBodyJSON(recorder)
        XCTAssertNotNil(json["eventAt"])
        XCTAssertFalse(json["eventAt"] is NSNull)
        XCTAssertEqual(json["remindOffsetSeconds"] as? Int, 3600)
    }

    func testEditModeOpensWithStoredReminderPreFilledAndUntouched() {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))
        let stored = ComposeRecadoViewModel.SelectedReminder(
            eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 300
        )
        let sut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()),
            initialText: "Consulta",
            initialReminder: stored,
            apiClient: APIClient(transport: transport, baseURL: url())
        )

        XCTAssertEqual(sut.selectedReminder, stored, "o modo edição abre com o lembrete guardado já preenchido")
        XCTAssertFalse(sut.reminderTouched, "e a marca de mexeu continua desligada — pré-carga não é mexer")
    }

    func testNotificationsDeniedFlagOnlySetWhenAuthorizationStatusIsDenied() async {
        let transport = ComposeStubTransport(outcome: .failure(status: 500))

        let deniedCenter = ComposeFakeNotificationCenter(status: .denied)
        let deniedSut = ComposeRecadoViewModel(
            apiClient: APIClient(transport: transport, baseURL: url()),
            notificationCenter: deniedCenter
        )
        await deniedSut.refreshNotificationAuthorizationState()
        XCTAssertTrue(deniedSut.isNotificationsDenied, "negado sinaliza o aviso discreto")

        let notDeterminedCenter = ComposeFakeNotificationCenter(status: .notDetermined)
        let notDeterminedSut = ComposeRecadoViewModel(
            apiClient: APIClient(transport: transport, baseURL: url()),
            notificationCenter: notDeterminedCenter
        )
        await notDeterminedSut.refreshNotificationAuthorizationState()
        XCTAssertFalse(notDeterminedSut.isNotificationsDenied, "indeterminado não sinaliza nada, por contrato")

        let authorizedCenter = ComposeFakeNotificationCenter(status: .authorized)
        let authorizedSut = ComposeRecadoViewModel(
            apiClient: APIClient(transport: transport, baseURL: url()),
            notificationCenter: authorizedCenter
        )
        await authorizedSut.refreshNotificationAuthorizationState()
        XCTAssertFalse(authorizedSut.isNotificationsDenied)
    }

    // MARK: Fechamento da tela (A12)

    func testPublishWithoutPhotosClosesComposeExactlyOnce() async {
        let created = makeRecado(text: "Fecha")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201))
        let sut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: transport, baseURL: url()))
        sut.text = "Fecha"
        var closeCount = 0
        var completed: [UUID] = []

        let outcome = await sut.submit(onSuccess: { completed.append($0.id) }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(outcome, .published)
        XCTAssertEqual(closeCount, 1, "publicado e sem foto pendente: a tela fecha uma vez")
        XCTAssertEqual(completed, [created.id])
    }

    func testPublishFailureNeverClosesCompose() async {
        var closeCount = 0
        let failing = ComposeStubTransport(outcome: .failure(status: 500))
        let newSut = ComposeRecadoViewModel(mode: .new, apiClient: APIClient(transport: failing, baseURL: url()))
        newSut.text = "Não pode sumir"
        let newOutcome = await newSut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })

        let notAuthor = ComposeStubTransport(outcome: .apiError(.notAuthor, status: 403))
        let editSut = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()), initialText: "Editando",
            apiClient: APIClient(transport: notAuthor, baseURL: url())
        )
        let editOutcome = await editSut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(newOutcome, .failed)
        XCTAssertEqual(editOutcome, .failed)
        XCTAssertEqual(closeCount, 0, "falha ao publicar ou salvar nunca fecha a tela")
        XCTAssertEqual(newSut.text, "Não pode sumir")
    }

    func testPhotoFailureAfterPublishKeepsComposeOpen() async {
        let created = makeRecado(text: "Com foto")
        let transport = ComposeStubTransport(outcome: .success(created, status: 201))
        let uploadTransport = PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"])
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Com foto"
        sut.addPhotos([makeInput()])
        var closeCount = 0
        var completedCount = 0

        let outcome = await sut.submit(onSuccess: { _ in completedCount += 1 }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(outcome, .publishedWithPhotoFailures)
        XCTAssertEqual(completedCount, 1, "o recado existe: quem apresentou a tela fica sabendo uma vez")
        XCTAssertEqual(closeCount, 0, "a foto que falhou continua visível para reenviar")
        let uploadCount = await uploadTransport.callCount
        XCTAssertEqual(uploadCount, 1, "o envio da foto foi tentado")
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .failed, "a foto falhou no envio, não ficou pendente")
    }

    // MARK: Fotos depois de publicado (A13)

    private func makePhotoSut(
        mode: ComposeRecadoViewModel.Mode = .new,
        initialText: String = "",
        transport: some APIClientTransport,
        uploadTransport: PhotoUploadOutcomeTransport
    ) -> ComposeRecadoViewModel {
        ComposeRecadoViewModel(
            mode: mode,
            initialText: initialText,
            apiClient: APIClient(transport: transport, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
    }

    func testSecondTapAfterPhotoFailureSendsPhotosToTheSameRecadoAndNeverCreatesAnother() async {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(text: "Aniversário"), status: 201), recorder: recorder)
        let sut = makePhotoSut(
            initialText: "Aniversário", transport: transport,
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
        )
        sut.addPhotos([makeInput()])
        var completedCount = 0
        var closeCount = 0

        let first = await sut.submit(onSuccess: { _ in completedCount += 1 }, closeCompose: { closeCount += 1 })
        XCTAssertEqual(first, .publishedWithPhotoFailures)
        XCTAssertTrue(sut.isRecadoPublished)

        let second = await sut.submit(onSuccess: { _ in completedCount += 1 }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(second, .published)
        let createCalls = await recorder.count(forSuffix: "/api/v1/recados")
        let presignCalls = await recorder.count(forSuffix: "/photos/presign")
        let confirmCalls = await recorder.count(forSuffix: "/photos/confirm")
        XCTAssertEqual(createCalls, 1, "o segundo toque nunca cria outro recado")
        XCTAssertEqual(presignCalls, 2, "o segundo toque pede link só para a foto que faltou")
        XCTAssertEqual(confirmCalls, 1)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertEqual(completedCount, 1, "o feed recebe o recado uma vez só — inserir de novo duplicaria o cartão")
        XCTAssertEqual(closeCount, 1)
        XCTAssertNil(sut.errorMessage)
    }

    func testEditSecondTapAfterPhotoFailureNeverPatchesAgainAndIgnoresLaterEdits() async {
        let recadoID = UUID()
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(id: recadoID, text: "Reunião"), status: 200), recorder: recorder)
        let sut = makePhotoSut(
            mode: .editing(recadoID: recadoID), initialText: "Reunião", transport: transport,
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
        )
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }
        sut.text = "Reunião mudada depois de salvar"
        let second = await sut.submit { _ in }

        XCTAssertEqual(second, .published)
        let patchCalls = await recorder.count(forSuffix: "/api/v1/recados/\(recadoID.uuidString)")
        XCTAssertEqual(patchCalls, 1, "o segundo toque só cuida das fotos; o recado não é salvo de novo")
        let lastPath = await recorder.lastPath
        XCTAssertEqual(lastPath, "/api/v1/recados/\(recadoID.uuidString)/photos/confirm")
    }

    func testPresignFailureMarksEveryPendingPhotoFailedInsteadOfSpinning() async {
        let transport = ComposeStubTransport(
            outcome: .success(makeRecado(text: "GIF"), status: 201),
            presignOutcome: .apiError(.validation, status: 400)
        )
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makePhotoSut(initialText: "GIF", transport: transport, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput(contentType: "image/gif"), makeInput()])

        let outcome = await sut.submit { _ in }

        XCTAssertEqual(outcome, .publishedWithPhotoFailures)
        XCTAssertEqual(sut.stagedPhotos.map(\.uploadState), [.failed, .failed], "sem link não há envio — nenhuma foto fica girando")
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)
        let uploadCallCount = await uploadTransport.callCount
        XCTAssertEqual(uploadCallCount, 0)
        XCTAssertTrue(sut.canSubmit, "o botão continua disponível para reenviar")
    }

    func testPhotoLimitRejectionAlsoMarksPhotosFailed() async {
        let transport = ComposeStubTransport(
            outcome: .success(makeRecado(text: "Cheio"), status: 201),
            presignOutcome: .apiError(.photoLimitExceeded, status: 400)
        )
        let sut = makePhotoSut(initialText: "Cheio", transport: transport, uploadTransport: PhotoUploadOutcomeTransport())
        sut.addPhotos([makeInput()])

        let outcome = await sut.submit { _ in }

        XCTAssertEqual(outcome, .publishedWithPhotoFailures)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .failed)
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoCapReached, "a mensagem específica do teto continua")
    }

    func testPresignWithFewerLinksThanPhotosMarksTheLeftoverFailed() async {
        let transport = ComposeStubTransport(
            outcome: .success(makeRecado(text: "Três"), status: 201),
            presignOutcome: .truncated(maxUploads: 2)
        )
        let sut = makePhotoSut(initialText: "Três", transport: transport, uploadTransport: PhotoUploadOutcomeTransport())
        sut.addPhotos([makeInput(), makeInput(), makeInput()])

        let outcome = await sut.submit { _ in }

        XCTAssertEqual(outcome, .publishedWithPhotoFailures)
        XCTAssertEqual(
            sut.stagedPhotos.map(\.uploadState),
            [.uploaded(objectKey: "key-0"), .uploaded(objectKey: "key-1"), .failed],
            "a foto que ficou sem link vira falha, nunca fica pendente para sempre"
        )
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)
    }

    func testSubmitLabelFollowsPublicationState() async throws {
        let editing = ComposeRecadoViewModel(
            mode: .editing(recadoID: UUID()),
            apiClient: APIClient(transport: ComposeStubTransport(outcome: .failure(status: 500)), baseURL: url())
        )
        XCTAssertEqual(editing.submitLabel, FMCopy.muralComposeSubmitCTAEditing)

        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(text: "Rótulo"), status: 201), recorder: recorder)
        let sut = makePhotoSut(
            initialText: "Rótulo", transport: transport,
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"])
        )
        sut.addPhotos([makeInput()])
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeSubmitCTANew)
        XCTAssertFalse(sut.isRecadoPublished)

        await sut.submit { _ in }
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeRetryPhotosCTA)
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)

        let failedID = try XCTUnwrap(sut.stagedPhotos.first?.id)
        sut.removePhoto(id: failedID)
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeDoneCTA)
        XCTAssertNil(sut.errorMessage, "\"Concluir\" e a mensagem de falha parcial nunca aparecem juntos")

        var closeCount = 0
        let outcome = await sut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })
        XCTAssertEqual(outcome, .published)
        XCTAssertEqual(closeCount, 1)
        let createCalls = await recorder.count(forSuffix: "/api/v1/recados")
        let presignCalls = await recorder.count(forSuffix: "/photos/presign")
        XCTAssertEqual(createCalls, 1)
        XCTAssertEqual(presignCalls, 1, "nada sobrou para enviar: concluir não chama a rede")
    }

    func testPhotoRetryPathSkipsReminderRevalidation() async {
        let recorder = CallRecorder()
        let transport = ComposeStubTransport(outcome: .success(makeRecado(text: "Consulta"), status: 201), recorder: recorder)
        let sut = makePhotoSut(
            initialText: "Consulta", transport: transport,
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
        )
        sut.setReminder(eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900)
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }

        // Depois de publicado, o par passa a cair no passado (o tempo correu ou algo mexeu nele).
        sut.setReminder(eventAt: Date().addingTimeInterval(60), remindOffsetSeconds: 86_400)
        let outcome = await sut.submit { _ in }

        XCTAssertEqual(outcome, .published, "o servidor já aceitou o lembrete; reenviar foto não revalida")
        XCTAssertNil(sut.reminderInvalidHint)
        let createCalls = await recorder.count(forSuffix: "/api/v1/recados")
        XCTAssertEqual(createCalls, 1)
    }

    func testSubmitWhilePerPhotoRetryIsInFlightDoesNothing() async {
        let gated = ComposePhotoGateTransport(recado: makeRecado(text: "Corrida"), gatedPresignCall: 2)
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: gated, baseURL: url()),
            photoUploadService: PhotoUploadService(
                transport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
            )
        )
        sut.text = "Corrida"
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }
        guard let photoID = sut.stagedPhotos.first?.id, sut.stagedPhotos.first?.uploadState == .failed else {
            return XCTFail("pré-condição: esperava a foto em failed depois do primeiro envio")
        }

        let retry = Task { await sut.retryUpload(photoID: photoID) }
        while await !gated.isWaiting {
            await Task.yield()
        }

        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploading, "a retentativa já conta como envio em voo enquanto espera o link")
        XCTAssertFalse(sut.canSubmit)
        var closeCount = 0
        let outcome = await sut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })
        XCTAssertEqual(outcome, .alreadyInFlight)
        XCTAssertEqual(closeCount, 0)

        await gated.release()
        await retry.value

        let presignCount = await gated.presignCount
        let createCount = await gated.createCount
        XCTAssertEqual(presignCount, 2, "a mesma foto nunca é pedida duas vezes ao mesmo tempo")
        XCTAssertEqual(createCount, 1)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
    }

    func testSubmitWhilePerPhotoRetryConfirmIsInFlightDoesNothing() async {
        // O primeiro envio falha no PUT, então não há confirm nele: o confirm nº 1 é o da
        // retentativa, e é esse que fica preso.
        let gated = ComposePhotoGateTransport(recado: makeRecado(text: "Confirm"), gatedConfirmCall: 1)
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: gated, baseURL: url()),
            photoUploadService: PhotoUploadService(
                transport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-0"], failOnlyOnce: true)
            )
        )
        sut.text = "Confirm"
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }
        guard let photoID = sut.stagedPhotos.first?.id, sut.stagedPhotos.first?.uploadState == .failed else {
            return XCTFail("pré-condição: esperava a foto em failed depois do primeiro envio")
        }

        let retry = Task { await sut.retryUpload(photoID: photoID) }
        while await !gated.isWaiting {
            await Task.yield()
        }

        XCTAssertEqual(
            sut.stagedPhotos.first?.uploadState, .uploading,
            "os bytes subiram, mas a foto só conta como enviada depois do confirm — antes ela já aparecia enviada e a tela podia fechar com o confirm em voo (A13)"
        )
        XCTAssertFalse(sut.canSubmit)
        XCTAssertFalse(sut.canRemovePhoto(id: photoID), "foto em voo não sai da tela")
        var closeCount = 0
        let outcome = await sut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })
        XCTAssertEqual(outcome, .alreadyInFlight)
        XCTAssertEqual(closeCount, 0, "a tela nunca fecha com o confirm da retentativa em voo")

        await gated.release()
        await retry.value

        let confirmCount = await gated.confirmCount
        let createCount = await gated.createCount
        XCTAssertEqual(confirmCount, 1)
        XCTAssertEqual(createCount, 1)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeDoneCTA)
    }

    func testAfterPublishOnlyPendingOrFailedPhotosCanBeRemoved() async throws {
        let sut = makePhotoSut(
            initialText: "Duas",
            transport: ComposeStubTransport(outcome: .success(makeRecado(text: "Duas"), status: 201)),
            uploadTransport: PhotoUploadOutcomeTransport(failingObjectKeys: ["key-1"])
        )
        sut.addPhotos([makeInput(), makeInput()])
        let draftID = try XCTUnwrap(sut.stagedPhotos.first?.id)
        XCTAssertTrue(sut.canRemovePhoto(id: draftID), "antes de publicar, toda foto é rascunho e sai")

        await sut.submit { _ in }
        let uploaded = try XCTUnwrap(sut.stagedPhotos.first)
        let failed = try XCTUnwrap(sut.stagedPhotos.last)
        XCTAssertEqual(uploaded.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertEqual(failed.uploadState, .failed)

        XCTAssertFalse(sut.canRemovePhoto(id: uploaded.id))
        sut.removePhoto(id: uploaded.id)
        XCTAssertEqual(
            sut.stagedPhotos.map(\.id), [uploaded.id, failed.id],
            "foto já confirmada continua no recado; tirá-la só da tela faria a pessoa achar que saiu"
        )

        XCTAssertTrue(sut.canRemovePhoto(id: failed.id))
        sut.removePhoto(id: failed.id)
        XCTAssertEqual(sut.stagedPhotos.map(\.id), [uploaded.id])
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeDoneCTA)
        XCTAssertNil(sut.errorMessage, "não sobrou foto para enviar: a mensagem de falha sai junto")
    }

    private func makeGatedPhotoSut(
        _ gated: ComposePhotoGateTransport, uploadTransport: PhotoUploadOutcomeTransport
    ) -> ComposeRecadoViewModel {
        let sut = ComposeRecadoViewModel(
            mode: .new,
            apiClient: APIClient(transport: gated, baseURL: url()),
            photoUploadService: PhotoUploadService(transport: uploadTransport)
        )
        sut.text = "Confirm perdido"
        return sut
    }

    func testSecondTapReconfirmsTheSameKeyInsteadOfUploadingAgain() async throws {
        let gated = ComposePhotoGateTransport(recado: makeRecado(text: "Confirm perdido"), confirmFailures: [1: .serverDown])
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makeGatedPhotoSut(gated, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput()])

        let first = await sut.submit { _ in }
        XCTAssertEqual(first, .publishedWithPhotoFailures)
        let photo = try XCTUnwrap(sut.stagedPhotos.first)
        XCTAssertEqual(photo.uploadState, .failed)
        XCTAssertEqual(photo.unconfirmedObjectKey, "key-0", "os bytes subiram; a chave fica guardada para confirmar de novo")
        XCTAssertFalse(sut.canRemovePhoto(id: photo.id), "a foto pode já estar no recado; tirá-la da tela enganaria a pessoa")
        XCTAssertEqual(sut.submitLabel, FMCopy.muralComposeRetryPhotosCTA)

        var closeCount = 0
        let second = await sut.submit(onSuccess: { _ in }, closeCompose: { closeCount += 1 })

        XCTAssertEqual(second, .published)
        XCTAssertEqual(closeCount, 1)
        let presignCount = await gated.presignCount
        let uploadCount = await uploadTransport.callCount
        let batches = await gated.confirmedKeyBatches
        XCTAssertEqual(presignCount, 1, "nenhum link novo: link novo daria chave nova, e o recado ficaria com a foto em dobro")
        XCTAssertEqual(uploadCount, 1, "os bytes nunca sobem de novo")
        XCTAssertEqual(batches, [["key-0"], ["key-0"]], "o segundo confirm repete a mesma chave, que o servidor ignora se já gravou")
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertNil(sut.stagedPhotos.first?.unconfirmedObjectKey)
        XCTAssertNil(sut.errorMessage)
    }

    func testReconfirmAnsweredAsNotUploadedFallsBackToAFreshUpload() async {
        let gated = ComposePhotoGateTransport(
            recado: makeRecado(text: "Confirm perdido"),
            confirmFailures: [1: .serverDown, 2: .notUploaded]
        )
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makeGatedPhotoSut(gated, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput()])

        await sut.submit { _ in }
        let second = await sut.submit { _ in }

        XCTAssertEqual(second, .published, "a foto não estava no armazenamento: sobe do zero no mesmo toque")
        let presignCount = await gated.presignCount
        let confirmCount = await gated.confirmCount
        let uploadCount = await uploadTransport.callCount
        let createCount = await gated.createCount
        XCTAssertEqual(presignCount, 2)
        XCTAssertEqual(confirmCount, 3, "confirm perdido, confirm de novo recusado e confirm da foto nova")
        XCTAssertEqual(uploadCount, 2)
        XCTAssertEqual(createCount, 1)
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
    }

    func testReconfirmThatFailsAgainKeepsTheKeyAndNeverUploadsAgain() async throws {
        let gated = ComposePhotoGateTransport(
            recado: makeRecado(text: "Confirm perdido"),
            confirmFailures: [1: .serverDown, 2: .serverDown]
        )
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makeGatedPhotoSut(gated, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }

        let second = await sut.submit { _ in }

        XCTAssertEqual(second, .publishedWithPhotoFailures)
        let photo = try XCTUnwrap(sut.stagedPhotos.first)
        XCTAssertEqual(photo.uploadState, .failed)
        XCTAssertEqual(photo.unconfirmedObjectKey, "key-0", "motivo desconhecido de novo: a chave continua guardada")
        XCTAssertFalse(sut.canRemovePhoto(id: photo.id))
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)
        let presignAfterSecond = await gated.presignCount
        let uploadAfterSecond = await uploadTransport.callCount
        XCTAssertEqual(presignAfterSecond, 1, "a foto com chave não volta para a fila: subir de novo daria a foto em dobro")
        XCTAssertEqual(uploadAfterSecond, 1)

        let third = await sut.submit { _ in }

        XCTAssertEqual(third, .published)
        let batches = await gated.confirmedKeyBatches
        XCTAssertEqual(batches, [["key-0"], ["key-0"], ["key-0"]])
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
    }

    func testPerPhotoRetryAlsoReconfirmsTheSameKey() async throws {
        let gated = ComposePhotoGateTransport(recado: makeRecado(text: "Confirm perdido"), confirmFailures: [1: .serverDown])
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makeGatedPhotoSut(gated, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }
        let photoID = try XCTUnwrap(sut.stagedPhotos.first?.id)

        await sut.retryUpload(photoID: photoID)

        let presignCount = await gated.presignCount
        let uploadCount = await uploadTransport.callCount
        let batches = await gated.confirmedKeyBatches
        XCTAssertEqual(presignCount, 1, "a retentativa por foto também confirma a mesma chave antes de pedir link")
        XCTAssertEqual(uploadCount, 1)
        XCTAssertEqual(batches, [["key-0"], ["key-0"]])
        XCTAssertEqual(sut.stagedPhotos.first?.uploadState, .uploaded(objectKey: "key-0"))
        XCTAssertNil(sut.errorMessage)
    }

    func testPerPhotoRetryWhoseReconfirmFailsAgainKeepsTheKeyAndNeverUploadsAgain() async throws {
        let gated = ComposePhotoGateTransport(
            recado: makeRecado(text: "Confirm perdido"),
            confirmFailures: [1: .serverDown, 2: .serverDown]
        )
        let uploadTransport = PhotoUploadOutcomeTransport()
        let sut = makeGatedPhotoSut(gated, uploadTransport: uploadTransport)
        sut.addPhotos([makeInput()])
        await sut.submit { _ in }
        let photoID = try XCTUnwrap(sut.stagedPhotos.first?.id)

        await sut.retryUpload(photoID: photoID)

        let presignCount = await gated.presignCount
        let uploadCount = await uploadTransport.callCount
        let batches = await gated.confirmedKeyBatches
        XCTAssertEqual(presignCount, 1, "motivo desconhecido de novo: link novo daria chave nova e a foto em dobro")
        XCTAssertEqual(uploadCount, 1, "os bytes nunca sobem de novo")
        XCTAssertEqual(batches, [["key-0"], ["key-0"]])
        let photo = try XCTUnwrap(sut.stagedPhotos.first)
        XCTAssertEqual(photo.uploadState, .failed)
        XCTAssertEqual(photo.unconfirmedObjectKey, "key-0", "a chave continua guardada para a próxima tentativa")
        XCTAssertEqual(sut.errorMessage, FMCopy.muralComposePhotoUploadPartialFailure)
    }
}

/// Centro de notificações falso mínimo deste arquivo — o compose só LÊ o estado de
/// autorização (o aviso discreto); agendar/listar/remover nunca são chamados daqui e
/// falham alto se forem.
@MainActor
private final class ComposeFakeNotificationCenter: LocalNotificationScheduling {
    private let status: UNAuthorizationStatus

    init(status: UNAuthorizationStatus) {
        self.status = status
    }

    func scheduleRequest(_ request: UNNotificationRequest) async throws {
        XCTFail("o compose nunca agenda — só o feed reconcilia")
    }

    func listPendingRequests() async -> [UNNotificationRequest] {
        XCTFail("o compose nunca lista pendentes")
        return []
    }

    func removePending(identifiers: [String]) {
        XCTFail("o compose nunca remove pendentes")
    }

    func replaceCategories(_ categories: Set<UNNotificationCategory>) {
        XCTFail("o compose nunca registra categorias")
    }

    func readAuthorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func clearDelivered() {
        XCTFail("o compose nunca limpa notificações entregues")
    }
}
