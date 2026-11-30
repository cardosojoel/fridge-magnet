import XCTest
import FridgeMagnetShared
import UserNotifications
@testable import FridgeMagnet

/// Transporte falso que roteia `GET api/v1/recados` (com/sem `?cursor=`) — dono deste
/// arquivo, sem estado compartilhado com stubs de outros arquivos de teste (mesmo padrão de
/// `HouseholdStubTransport`/`OnboardingStubTransport`). `actor` porque alguns testes trocam
/// a página programada entre chamadas (`setPage(forCursor:)`), e `MuralFeedViewModel` chama
/// `feed(cursor:)` de dentro de um contexto MainActor concorrente com o teste.
private actor MuralFeedStubTransport: APIClientTransport {
    enum Outcome {
        case page(RecadoFeedPage)
        case failure(status: Int)
    }

    /// Resposta simulada de `POST api/v1/recados/photos/urls` (plano 02-06 Task 3).
    enum PhotoURLsOutcome {
        case success(PhotoDownloadURLsResponse)
        case failure(status: Int)
    }

    /// Resultado simulado de `PUT api/v1/recados/:id/reactions` (plano 02-07 Task 1).
    enum SetReactionOutcome {
        case success(RecadoReactionSummaryDTO)
        case failure(status: Int)
    }

    /// Resultado simulado de `DELETE api/v1/recados/:id/reactions` (plano 02-07 Task 1).
    enum ClearReactionOutcome {
        case success
        case failure(status: Int)
    }

    /// Resultado simulado das quatro rotas de mutação de fixar/arquivar (plano 02-12
    /// Task 2) — `PUT/DELETE .../pin` e `PUT/DELETE .../archive`, distinguidas por método
    /// HTTP como já se faz com reação. Padrão de falha 500: um teste que não programa a
    /// rota e mesmo assim a chama deve falhar alto, não passar por acidente.
    enum MutationOutcome {
        case success(RecadoDTO)
        case failure(status: Int)
    }

    /// Página devolvida quando `cursor` é `nil` (primeira carga/`reloadFromTop`).
    private var firstPageOutcome: Outcome
    /// Páginas devolvidas por cursor explícito (`loadNextPage`), chave = valor do cursor.
    private var cursoredOutcomes: [Int64: Outcome]
    private var photoURLsOutcome: PhotoURLsOutcome = .success(PhotoDownloadURLsResponse(recados: []))
    private var setReactionOutcome: SetReactionOutcome = .success(RecadoReactionSummaryDTO(reactions: [], myReaction: nil))
    private var clearReactionOutcome: ClearReactionOutcome = .success
    private var pinOutcome: MutationOutcome = .failure(status: 500)
    private var unpinOutcome: MutationOutcome = .failure(status: 500)
    private var archiveOutcome: MutationOutcome = .failure(status: 500)
    private var unarchiveOutcome: MutationOutcome = .failure(status: 500)
    private(set) var callCount = 0
    private(set) var photoURLsCallCount = 0
    private(set) var setReactionCallCount = 0
    private(set) var clearReactionCallCount = 0
    private(set) var pinCallCount = 0
    private(set) var unpinCallCount = 0
    private(set) var archiveCallCount = 0
    private(set) var unarchiveCallCount = 0
    /// Um elemento por chamada a `photos/urls`, na ordem em que ocorreram — os
    /// `recadoIDs` que o corpo daquela chamada pediu.
    private(set) var photoURLsRequestedIDs: [[UUID]] = []
    /// Um elemento por chamada a `PUT .../reactions`, na ordem em que ocorreram.
    private(set) var setReactionRequestedKinds: [ReactionKind] = []

    init(firstPage: Outcome, cursoredPages: [Int64: Outcome] = [:]) {
        self.firstPageOutcome = firstPage
        self.cursoredOutcomes = cursoredPages
    }

    func setFirstPage(_ outcome: Outcome) {
        firstPageOutcome = outcome
    }

    func setPage(_ outcome: Outcome, forCursor cursor: Int64) {
        cursoredOutcomes[cursor] = outcome
    }

    func setPhotoURLsOutcome(_ outcome: PhotoURLsOutcome) {
        photoURLsOutcome = outcome
    }

    func setSetReactionOutcome(_ outcome: SetReactionOutcome) {
        setReactionOutcome = outcome
    }

    func setClearReactionOutcome(_ outcome: ClearReactionOutcome) {
        clearReactionOutcome = outcome
    }

    func setPinOutcome(_ outcome: MutationOutcome) {
        pinOutcome = outcome
    }

    func setUnpinOutcome(_ outcome: MutationOutcome) {
        unpinOutcome = outcome
    }

    func setArchiveOutcome(_ outcome: MutationOutcome) {
        archiveOutcome = outcome
    }

    func setUnarchiveOutcome(_ outcome: MutationOutcome) {
        unarchiveOutcome = outcome
    }

    /// Resposta simulada de `POST api/v1/recados/reminders/active` (A10). Padrão FALHA de
    /// propósito: um teste que não programa a rota nunca poda nada — e, como alguns testes
    /// usam o centro de notificações real, uma falha nunca remove lembrete real do aparelho
    /// de quem roda a suíte.
    enum ActiveRemindersOutcome {
        case success([UUID])
        case failure(status: Int)
    }
    private var activeRemindersOutcome: ActiveRemindersOutcome = .failure(status: 500)
    /// Um elemento por chamada, na ordem — os ids que o corpo daquela chamada pediu.
    private(set) var activeRemindersRequestedIDs: [[UUID]] = []
    /// Trava opcional da resposta da consulta (teste de troca de conta no meio da consulta).
    private var holdsActiveReminders = false
    private var activeRemindersContinuation: CheckedContinuation<Void, Never>?
    private(set) var isActiveRemindersWaiting = false

    func setActiveRemindersOutcome(_ outcome: ActiveRemindersOutcome) {
        activeRemindersOutcome = outcome
    }

    func holdActiveReminders() {
        holdsActiveReminders = true
    }

    func releaseActiveReminders() {
        holdsActiveReminders = false
        activeRemindersContinuation?.resume()
        activeRemindersContinuation = nil
    }

    private func encodeActiveReminders(request: URLRequest, url: URL) async throws -> (Data, HTTPURLResponse) {
        if let body = request.httpBody, let decoded = try? JSONDecoder().decode(ActiveReminderLookupRequest.self, from: body) {
            activeRemindersRequestedIDs.append(decoded.recadoIDs)
        }
        if holdsActiveReminders {
            isActiveRemindersWaiting = true
            await withCheckedContinuation { continuation in
                activeRemindersContinuation = continuation
            }
        }
        switch activeRemindersOutcome {
        case .success(let ids):
            let data = try ServerWire.encoder.encode(ActiveReminderLookupResponse(activeRecadoIDs: ids))
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .failure(let status):
            return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        if url.path.hasSuffix("/reminders/active") {
            return try await encodeActiveReminders(request: request, url: url)
        }
        if url.path.hasSuffix("/photos/urls") {
            return try encodePhotoURLs(request: request, url: url)
        }
        if url.path.hasSuffix("/reactions") {
            return try encodeReaction(request: request, url: url)
        }
        if url.path.hasSuffix("/pin") {
            if request.httpMethod == "PUT" {
                pinCallCount += 1
                return try Self.encodeMutation(pinOutcome, url: url)
            }
            unpinCallCount += 1
            return try Self.encodeMutation(unpinOutcome, url: url)
        }
        if url.path.hasSuffix("/archive") {
            if request.httpMethod == "PUT" {
                archiveCallCount += 1
                return try Self.encodeMutation(archiveOutcome, url: url)
            }
            unarchiveCallCount += 1
            return try Self.encodeMutation(unarchiveOutcome, url: url)
        }

        callCount += 1
        let cursor = Self.cursor(from: url)
        let outcome = cursor.flatMap { cursoredOutcomes[$0] } ?? firstPageOutcome
        return try Self.encode(outcome, url: url)
    }

    private static func encodeMutation(_ outcome: MutationOutcome, url: URL) throws -> (Data, HTTPURLResponse) {
        switch outcome {
        case .success(let dto):
            let data = try ServerWire.encoder.encode(dto)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .failure(let status):
            return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    private func encodeReaction(request: URLRequest, url: URL) throws -> (Data, HTTPURLResponse) {
        if request.httpMethod == "PUT" {
            setReactionCallCount += 1
            if let body = request.httpBody, let decoded = try? JSONDecoder().decode(SetReactionRequest.self, from: body) {
                setReactionRequestedKinds.append(decoded.kind)
            }
            switch setReactionOutcome {
            case .success(let summary):
                let data = try ServerWire.encoder.encode(summary)
                return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            case .failure(let status):
                return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
        } else {
            clearReactionCallCount += 1
            switch clearReactionOutcome {
            case .success:
                return (Data(), HTTPURLResponse(url: url, statusCode: 204, httpVersion: nil, headerFields: nil)!)
            case .failure(let status):
                return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
        }
    }

    private func encodePhotoURLs(request: URLRequest, url: URL) throws -> (Data, HTTPURLResponse) {
        photoURLsCallCount += 1
        if let body = request.httpBody, let decoded = try? JSONDecoder().decode(PhotoDownloadURLsRequest.self, from: body) {
            photoURLsRequestedIDs.append(decoded.recadoIDs)
        }
        switch photoURLsOutcome {
        case .success(let response):
            let data = try ServerWire.encoder.encode(response)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .failure(let status):
            return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    private static func cursor(from url: URL) -> Int64? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        return components.queryItems?.first(where: { $0.name == "cursor" }).flatMap { Int64($0.value ?? "") }
    }

    private static func encode(_ outcome: Outcome, url: URL) throws -> (Data, HTTPURLResponse) {
        switch outcome {
        case .page(let page):
            let data = try ServerWire.encoder.encode(page)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        case .failure(let status):
            return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }
}

/// Transporte que bloqueia dentro de `send(_:)` até `release()` ser chamado — mesmo molde de
/// `GatedTransport` em `OnboardingViewModelTests.swift`, usado só para o caso de
/// `loadNextPage()` concorrente.
private actor MuralFeedGatedTransport: APIClientTransport {
    private let page: RecadoFeedPage
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var callCount = 0

    init(page: RecadoFeedPage) {
        self.page = page
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        // A10: a poda pelo conjunto vivo roda depois de toda carga e, nestes testes, sobre o
        // centro de notificações REAL (agendador padrão). Responde falha na hora, sem contar
        // como chamada do feed e sem travar — senão um lembrete de recado pendente no Mac de
        // quem roda a suíte viraria a "segunda chamada do feed" e o teste travaria só ali.
        if request.url!.path.hasSuffix("/reminders/active") {
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!)
        }
        callCount += 1
        await waitUntilReleased()
        let data = try ServerWire.encoder.encode(page)
        return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }

    private func waitUntilReleased() async {
        if released { return }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }
}

/// Transporte que só bloqueia requests com `?cursor=` (a chamada de `loadNextPage()`) — a
/// primeira página (`load()`, sem `cursor`) responde imediatamente, para o teste de
/// concorrência poder popular `nextCursor` antes de exercitar a guarda de "já em voo".
private actor MuralFeedConcurrencyGateTransport: APIClientTransport {
    private let firstPage: RecadoFeedPage
    private let nextPage: RecadoFeedPage
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var nextPageCallCount = 0
    private(set) var isWaiting = false

    init(firstPage: RecadoFeedPage, nextPage: RecadoFeedPage) {
        self.firstPage = firstPage
        self.nextPage = nextPage
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        let hasCursor = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.contains(where: { $0.name == "cursor" }) ?? false
        guard hasCursor else {
            let data = try ServerWire.encoder.encode(firstPage)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        nextPageCallCount += 1
        await waitUntilReleased()
        let data = try ServerWire.encoder.encode(nextPage)
        return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    private func waitUntilReleased() async {
        if released { return }
        isWaiting = true
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }
}

/// Transporte que bloqueia cada chamada de `PUT .../reactions` até ser liberada
/// individualmente, por índice de chamada — usado só pelo teste de duas alternâncias
/// concorrentes no mesmo recado (plano 02-07 Task 1), para controlar exatamente qual resposta
/// do servidor "chega" por último. Só chamadas a `.../reactions` são bloqueadas — a carga
/// inicial do feed (`sut.load()`, que também passa por este transporte) responde na hora com
/// `page`, senão `load()` nunca voltaria (ficaria esperando um "release" que o teste nunca
/// pede para uma chamada que ele nem sabe que existe).
private actor MuralFeedReactionGatedTransport: APIClientTransport {
    private let page: RecadoFeedPage
    private let responses: [RecadoReactionSummaryDTO]
    private var reactionCallCount = 0
    private var continuations: [Int: CheckedContinuation<Void, Never>] = [:]
    private var releasedIndexes: Set<Int> = []
    private(set) var waitingIndexes: Set<Int> = []

    init(page: RecadoFeedPage, responses: [RecadoReactionSummaryDTO]) {
        self.page = page
        self.responses = responses
    }

    func release(callIndex: Int) {
        releasedIndexes.insert(callIndex)
        continuations[callIndex]?.resume()
        continuations[callIndex] = nil
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        guard url.path.hasSuffix("/reactions") else {
            let data = try ServerWire.encoder.encode(page)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let index = reactionCallCount
        reactionCallCount += 1
        await waitUntilReleased(index)
        let data = try ServerWire.encoder.encode(responses[index])
        return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    private func waitUntilReleased(_ index: Int) async {
        if releasedIndexes.contains(index) { return }
        waitingIndexes.insert(index)
        await withCheckedContinuation { continuation in
            continuations[index] = continuation
        }
    }
}

/// Transporte que responde `PUT .../archive` na hora, mas bloqueia a recarga do feed (a
/// segunda chamada sem cursor) até `release()` — usado só pelo caso que prova que a remoção
/// local do cartão acontece ANTES da resposta da recarga chegar (a animação de remoção deve
/// acontecer no momento do toque, plano 02-12 Task 2).
private actor MuralFeedArchiveGatedTransport: APIClientTransport {
    private let firstPage: RecadoFeedPage
    private let reloadPage: RecadoFeedPage
    private let archiveResponse: RecadoDTO
    private var feedCallCount = 0
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var isReloadWaiting = false

    init(firstPage: RecadoFeedPage, reloadPage: RecadoFeedPage, archiveResponse: RecadoDTO) {
        self.firstPage = firstPage
        self.reloadPage = reloadPage
        self.archiveResponse = archiveResponse
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        // A10: a poda pelo conjunto vivo roda depois de toda carga e, nestes testes, sobre o
        // centro de notificações REAL (agendador padrão). Responde falha na hora, sem contar
        // como chamada do feed e sem travar — senão um lembrete de recado pendente no Mac de
        // quem roda a suíte viraria a "segunda chamada do feed" e o teste travaria só ali.
        if request.url!.path.hasSuffix("/reminders/active") {
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!)
        }
        let url = request.url!
        if url.path.hasSuffix("/archive") {
            let data = try ServerWire.encoder.encode(archiveResponse)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        feedCallCount += 1
        if feedCallCount == 1 {
            let data = try ServerWire.encoder.encode(firstPage)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        isReloadWaiting = true
        await waitUntilReleased()
        let data = try ServerWire.encoder.encode(reloadPage)
        return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    private func waitUntilReleased() async {
        if released { return }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }
}

/// Centro de notificações falso local deste arquivo (mesma disciplina de stub por arquivo
/// dos transportes acima) — o view-model recebe um agendador REAL
/// (`RecadoReminderScheduler`) construído sobre este centro falso: o que se prova aqui é
/// a ligação das quatro entradas de dado do mural, não a regra interna do agendador (essa
/// é provada em `RecadoReminderSchedulerTests`).
@MainActor
private final class MuralFeedFakeNotificationCenter: LocalNotificationScheduling {
    private(set) var scheduledRequests: [UNNotificationRequest] = []
    private(set) var removedIdentifiers: [String] = []
    var pendingRequests: [UNNotificationRequest] = []

    func scheduleRequest(_ request: UNNotificationRequest) async throws {
        scheduledRequests.append(request)
        pendingRequests.removeAll { $0.identifier == request.identifier }
        pendingRequests.append(request)
    }

    func listPendingRequests() async -> [UNNotificationRequest] {
        pendingRequests
    }

    func removePending(identifiers: [String]) {
        removedIdentifiers.append(contentsOf: identifiers)
        pendingRequests.removeAll { identifiers.contains($0.identifier) }
    }

    func replaceCategories(_ categories: Set<UNNotificationCategory>) {}

    func readAuthorizationStatus() async -> UNAuthorizationStatus {
        .authorized
    }

    func clearDelivered() {}
}

/// Marca, do lado do teste, que uma tarefa terminou — para esperar com prazo sem travar a
/// suíte quando ela não termina.
@MainActor
private final class MuralFeedCompletionFlag {
    var isDone = false
}

@MainActor
final class MuralFeedViewModelTests: XCTestCase {
    private func url() -> URL { URL(string: "http://test.local")! }

    private func makeRecado(
        id: UUID = UUID(), sequence: Int64, text: String = "Oi", photos: [RecadoPhotoRefDTO] = [],
        pinnedAt: Date? = nil, canPin: Bool = false, canArchive: Bool = false,
        eventAt: Date? = nil, remindOffsetSeconds: Int? = nil
    ) -> RecadoDTO {
        RecadoDTO(
            id: id,
            authorID: UUID(),
            authorDisplayName: "Alguém",
            isMine: false,
            text: text,
            sequence: sequence,
            createdAt: Date(),
            updatedAt: Date(),
            photos: photos,
            mentions: [],
            reactions: [],
            myReaction: nil,
            commentCount: 0,
            latestComments: [],
            pinnedAt: pinnedAt,
            canPin: canPin,
            canArchive: canArchive,
            eventAt: eventAt,
            remindOffsetSeconds: remindOffsetSeconds
        )
    }

    // MARK: load()

    func testLoadWithThreeItemsLeadsToLoadedInServerOrder() async {
        let items = [makeRecado(sequence: 3), makeRecado(sequence: 2), makeRecado(sequence: 1)]
        let page = RecadoFeedPage(items: items, nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        guard case .loaded(let loadedItems) = sut.state else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(loadedItems.map(\.id), items.map(\.id), "o cliente não reordena")
    }

    func testLoadWithEmptyPageAndNilCursorIsEmptyStateNotError() async {
        let page = RecadoFeedPage(items: [], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        guard case .loaded(let loadedItems) = sut.state else {
            return XCTFail("página vazia é o estado vazio, não erro")
        }
        XCTAssertTrue(loadedItems.isEmpty)
    }

    func testLoadFailurePreservesLastGoodList() async {
        let items = [makeRecado(sequence: 1)]
        let page = RecadoFeedPage(items: items, nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await transport.setFirstPage(.failure(status: 500))
        await sut.load()

        guard case .error(let message, let lastGood) = sut.state else {
            return XCTFail("esperava .error")
        }
        XCTAssertEqual(message, FMCopy.muralFeedLoadError)
        XCTAssertEqual(lastGood?.map(\.id), items.map(\.id))
    }

    // MARK: loadNextPage()

    func testLoadNextPageAppendsWithoutRemovingOrDuplicating() async {
        let firstItems = [makeRecado(sequence: 2), makeRecado(sequence: 1)]
        let firstPage = RecadoFeedPage(items: firstItems, nextCursor: 1)
        let secondItems = [makeRecado(sequence: 0)]
        let secondPage = RecadoFeedPage(items: secondItems, nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage), cursoredPages: [1: .page(secondPage)])
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.loadNextPage()

        guard case .loaded(let loadedItems) = sut.state else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(loadedItems.map(\.id), (firstItems + secondItems).map(\.id))
        XCTAssertEqual(Set(loadedItems.map(\.id)).count, loadedItems.count, "nenhum id duplicado")
    }

    func testLoadNextPageWithNilCursorMakesNoNetworkCall() async {
        let page = RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()
        let callCountAfterLoad = await transport.callCount

        await sut.loadNextPage()

        let callCountAfterAttempt = await transport.callCount
        XCTAssertEqual(callCountAfterAttempt, callCountAfterLoad, "sem nextCursor, nenhuma chamada de rede")
    }

    func testConcurrentLoadNextPageCallsTriggerExactlyOneNetworkCall() async {
        let firstPage = RecadoFeedPage(items: [makeRecado(sequence: 2)], nextCursor: 1)
        let nextPage = RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil)
        let transport = MuralFeedConcurrencyGateTransport(firstPage: firstPage, nextPage: nextPage)
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        let task1 = Task { await sut.loadNextPage() }
        let task2 = Task { await sut.loadNextPage() }

        // Espera deterministicamente até a primeira chamada de `loadNextPage()` suspender
        // dentro do transporte bloqueante — só então a guarda de "já em voo" teve chance de
        // rejeitar a segunda chamada concorrente. Limite de iterações (em vez de um `while
        // true`) para o teste falhar rápido em vez de travar a suíte se a suposição de
        // "vai suspender" deixar de valer.
        var attempts = 0
        while await !transport.isWaiting, attempts < 10_000 {
            await Task.yield()
            attempts += 1
        }
        guard await transport.isWaiting else {
            await transport.release()
            _ = await (task1.value, task2.value)
            return XCTFail("transporte nunca suspendeu — loadNextPage() não chamou a rede como esperado")
        }
        await Task.yield()
        await transport.release()
        await task1.value
        await task2.value

        let callCount = await transport.nextPageCallCount
        XCTAssertEqual(callCount, 1, "loadNextPage() concorrente dispara exatamente uma chamada de rede")
    }

    func testLoadNextPageFailurePutsPageStateFailedAndKeepsLoadedItems() async {
        let firstItems = [makeRecado(sequence: 2)]
        let firstPage = RecadoFeedPage(items: firstItems, nextCursor: 1)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage), cursoredPages: [1: .failure(status: 500)])
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.loadNextPage()

        guard case .failed(let message) = sut.pageState else {
            return XCTFail("esperava .failed")
        }
        XCTAssertEqual(message, FMCopy.muralFeedLoadMoreError)
        XCTAssertEqual(sut.items.map(\.id), firstItems.map(\.id), "itens já carregados continuam em items")
    }

    func testRetryNextPageRefetchesSameCursorAfterFailure() async {
        let firstItems = [makeRecado(sequence: 2)]
        let firstPage = RecadoFeedPage(items: firstItems, nextCursor: 1)
        let secondItems = [makeRecado(sequence: 1)]
        let secondPage = RecadoFeedPage(items: secondItems, nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage), cursoredPages: [1: .failure(status: 500)])
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()
        await sut.loadNextPage()
        guard case .failed = sut.pageState else {
            return XCTFail("pré-condição: esperava falha antes da retentativa")
        }

        await transport.setPage(.page(secondPage), forCursor: 1)
        await sut.retryNextPage()

        XCTAssertEqual(sut.pageState, .exhausted)
        XCTAssertEqual(sut.items.map(\.id), (firstItems + secondItems).map(\.id))
    }

    // MARK: reloadFromTop()

    func testReloadFromTopDiscardsCursorAndReplacesListFromFirstPage() async {
        let firstItems = [makeRecado(sequence: 2)]
        let firstPage = RecadoFeedPage(items: firstItems, nextCursor: 1)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        let refreshedItems = [makeRecado(sequence: 5)]
        await transport.setFirstPage(.page(RecadoFeedPage(items: refreshedItems, nextCursor: nil)))
        await sut.reloadFromTop()

        guard case .loaded(let loadedItems) = sut.state else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(loadedItems.map(\.id), refreshedItems.map(\.id), "substitui a lista, não soma")
    }

    // MARK: insertLocally(_:)

    func testInsertLocallyPutsNewRecadoFirstWithoutNetworkCall() async {
        let firstItems = [makeRecado(sequence: 2)]
        let firstPage = RecadoFeedPage(items: firstItems, nextCursor: nil)
        let gated = MuralFeedGatedTransport(page: firstPage)
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: gated, baseURL: url()))
        await gated.release()
        await sut.load()
        let callCountBeforeInsert = await gated.callCount

        let newRecado = makeRecado(sequence: 3, text: "Recém publicado")
        await sut.insertLocally(newRecado)

        let callCountAfterInsert = await gated.callCount
        XCTAssertEqual(callCountAfterInsert, callCountBeforeInsert, "insertLocally nunca chama a rede")
        guard case .loaded(let loadedItems) = sut.state else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(loadedItems.first?.id, newRecado.id)
    }

    // MARK: photoURLs(for:) / busca em lote (plano 02-06 Task 3)

    private func makeDownload(id: UUID, url downloadURL: URL = URL(string: "https://storage.example.com/a.jpg")!) -> PhotoDownloadDTO {
        PhotoDownloadDTO(id: id, position: 0, downloadURL: downloadURL, expiresAt: Date().addingTimeInterval(3600))
    }

    func testLoadWithTwoOfThreeRecadosHavingPhotosTriggersExactlyOnePhotoURLsCallWithTheirIDs() async {
        let photoID1 = UUID()
        let photoID2 = UUID()
        let withPhoto1 = makeRecado(sequence: 3, photos: [RecadoPhotoRefDTO(id: photoID1, position: 0)])
        let withoutPhoto = makeRecado(sequence: 2)
        let withPhoto2 = makeRecado(sequence: 1, photos: [RecadoPhotoRefDTO(id: photoID2, position: 0)])
        let page = RecadoFeedPage(items: [withPhoto1, withoutPhoto, withPhoto2], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        let photoURLsCallCount = await transport.photoURLsCallCount
        XCTAssertEqual(photoURLsCallCount, 1, "uma chamada em lote, não uma por recado")
        let requestedIDs = await transport.photoURLsRequestedIDs.last
        XCTAssertEqual(Set(requestedIDs ?? []), Set([withPhoto1.id, withPhoto2.id]))
    }

    func testLoadWithNoRecadoHavingPhotosTriggersNoPhotoURLsCall() async {
        let page = RecadoFeedPage(items: [makeRecado(sequence: 1), makeRecado(sequence: 2)], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        let photoURLsCallCount = await transport.photoURLsCallCount
        XCTAssertEqual(photoURLsCallCount, 0, "nenhum recado com foto, nenhuma chamada de URLs")
    }

    func testPhotoURLsExposedByPhotoURLsForAfterLoad() async {
        let photoID = UUID()
        let recado = makeRecado(sequence: 1, photos: [RecadoPhotoRefDTO(id: photoID, position: 0)])
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let download = makeDownload(id: photoID)
        await transport.setPhotoURLsOutcome(
            .success(PhotoDownloadURLsResponse(recados: [RecadoPhotoURLsDTO(recadoID: recado.id, photos: [download])]))
        )
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        XCTAssertEqual(sut.photoURLs(for: recado.id).map(\.id), [photoID])
    }

    func testLoadNextPageOnlyFetchesURLsForNewPageRecadosNotAlreadyLoadedOnes() async {
        let firstItem = makeRecado(sequence: 2, photos: [RecadoPhotoRefDTO(id: UUID(), position: 0)])
        let firstPage = RecadoFeedPage(items: [firstItem], nextCursor: 1)
        let secondItem = makeRecado(sequence: 1, photos: [RecadoPhotoRefDTO(id: UUID(), position: 0)])
        let secondPage = RecadoFeedPage(items: [secondItem], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage), cursoredPages: [1: .page(secondPage)])
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()
        let requestsAfterFirstLoad = await transport.photoURLsRequestedIDs.count

        await sut.loadNextPage()

        let requestsAfterNextPage = await transport.photoURLsRequestedIDs
        XCTAssertEqual(requestsAfterNextPage.count, requestsAfterFirstLoad + 1)
        XCTAssertEqual(requestsAfterNextPage.last, [secondItem.id], "só busca URLs dos recados da página nova")
    }

    func testReloadFromTopDiscardsPhotoURLsMapAndRefetches() async {
        let photoID = UUID()
        let recado = makeRecado(sequence: 1, photos: [RecadoPhotoRefDTO(id: photoID, position: 0)])
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let download = makeDownload(id: photoID)
        await transport.setPhotoURLsOutcome(
            .success(PhotoDownloadURLsResponse(recados: [RecadoPhotoURLsDTO(recadoID: recado.id, photos: [download])]))
        )
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()
        XCTAssertFalse(sut.photoURLs(for: recado.id).isEmpty)

        await sut.reloadFromTop()

        let photoURLsCallCount = await transport.photoURLsCallCount
        XCTAssertEqual(photoURLsCallCount, 2, "busca de novo depois do refresh — URL assinada tem validade curta")
        XCTAssertFalse(sut.photoURLs(for: recado.id).isEmpty, "mapa repopulado depois do refetch")
    }

    func testPhotoURLsFetchFailureDoesNotPutFeedInErrorState() async {
        let recado = makeRecado(sequence: 1, photos: [RecadoPhotoRefDTO(id: UUID(), position: 0)])
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        await transport.setPhotoURLsOutcome(.failure(status: 500))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        guard case .loaded(let items) = sut.state else {
            return XCTFail("uma falha na busca de URLs de foto nunca deve pôr o feed em .error")
        }
        XCTAssertEqual(items.map(\.id), [recado.id], "o recado continua visível com o texto")
        XCTAssertTrue(sut.photoURLs(for: recado.id).isEmpty, "só o carrossel daquele recado fica sem imagem")
    }

    func testPhotoURLsMapIsInMemoryOnlyNeverSharedAcrossViewModelInstances() async {
        let photoID = UUID()
        let recado = makeRecado(sequence: 1, photos: [RecadoPhotoRefDTO(id: photoID, position: 0)])
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let download = makeDownload(id: photoID)
        await transport.setPhotoURLsOutcome(
            .success(PhotoDownloadURLsResponse(recados: [RecadoPhotoURLsDTO(recadoID: recado.id, photos: [download])]))
        )
        let sut1 = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut1.load()
        XCTAssertFalse(sut1.photoURLs(for: recado.id).isEmpty)

        // Uma segunda instância, apontando pro mesmo transporte, nunca deveria "herdar" URLs
        // já buscadas pela primeira — se o mapa fosse persistido em algo compartilhado
        // (UserDefaults, disco), este teste falharia.
        let sut2 = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        XCTAssertTrue(sut2.photoURLs(for: recado.id).isEmpty, "o mapa de URLs é só de memória, por instância")
    }

    // MARK: toggleReaction(recadoID:kind:) (plano 02-07 Task 1)

    private func makeRecadoWithReaction(
        reactions: [ReactionCountDTO] = [], myReaction: ReactionKind? = nil
    ) -> RecadoDTO {
        var recado = makeRecado(sequence: 1)
        recado.reactions = reactions
        recado.myReaction = myReaction
        return recado
    }

    func testToggleReactionWithoutPriorReactionAppliesLocalOptimismBeforeNetworkResolves() async {
        let recado = makeRecadoWithReaction()
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let gated = MuralFeedReactionGatedTransport(
            page: page, responses: [RecadoReactionSummaryDTO(reactions: [ReactionCountDTO(kind: .love, count: 1)], myReaction: .love)]
        )
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: gated, baseURL: url()))
        await sut.load()

        let task = Task { await sut.toggleReaction(recadoID: recado.id, kind: .love) }
        var attempts = 0
        while await gated.waitingIndexes.isEmpty, attempts < 10_000 {
            await Task.yield()
            attempts += 1
        }

        // Enquanto a requisição de rede ainda está em voo, o otimismo local já aplicou.
        guard case .loaded(let items) = sut.state, let item = items.first(where: { $0.id == recado.id }) else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(item.myReaction, .love, "alternância otimista aplica na hora, antes da rede resolver")

        await gated.release(callIndex: 0)
        await task.value
    }

    func testToggleReactionWithDifferentKindReplacesInsteadOfAccumulating() async {
        let recado = makeRecadoWithReaction(reactions: [ReactionCountDTO(kind: .love, count: 1)], myReaction: .love)
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        await transport.setSetReactionOutcome(
            .success(RecadoReactionSummaryDTO(reactions: [ReactionCountDTO(kind: .laugh, count: 1)], myReaction: .laugh))
        )
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.toggleReaction(recadoID: recado.id, kind: .laugh)

        guard case .loaded(let items) = sut.state, let item = items.first(where: { $0.id == recado.id }) else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(item.myReaction, .laugh, "trocar de emoji substitui a anterior, D-07b")
        XCTAssertEqual(item.reactions.count, 1, "nunca acumula duas reações do mesmo requisitante")
        let setReactionKinds = await transport.setReactionRequestedKinds
        XCTAssertEqual(setReactionKinds, [.laugh], "chama a rota de definir, não a de remover")
    }

    func testToggleReactionWithSameActiveKindClearsAndCallsClearRoute() async {
        let recado = makeRecadoWithReaction(reactions: [ReactionCountDTO(kind: .love, count: 1)], myReaction: .love)
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.toggleReaction(recadoID: recado.id, kind: .love)

        guard case .loaded(let items) = sut.state, let item = items.first(where: { $0.id == recado.id }) else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertNil(item.myReaction, "tocar de novo no emoji ativo limpa a reação")
        XCTAssertTrue(item.reactions.isEmpty)
        let clearCallCount = await transport.clearReactionCallCount
        XCTAssertEqual(clearCallCount, 1, "chama a rota de remover, não a de definir")
    }

    func testToggleReactionSuccessReplacesLocalSummaryWithServerSummary() async {
        let recado = makeRecadoWithReaction()
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let serverSummary = RecadoReactionSummaryDTO(reactions: [ReactionCountDTO(kind: .love, count: 5)], myReaction: .love)
        await transport.setSetReactionOutcome(.success(serverSummary))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.toggleReaction(recadoID: recado.id, kind: .love)

        guard case .loaded(let items) = sut.state, let item = items.first(where: { $0.id == recado.id }) else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(item.reactions, serverSummary.reactions, "o resumo local é substituído pelo do servidor")
        XCTAssertEqual(item.myReaction, serverSummary.myReaction)
    }

    func testToggleReactionFailureRevertsExactlyToPriorStateAndSetsActionErrorMessage() async {
        let otherRecado = makeRecado(sequence: 2)
        let recado = makeRecadoWithReaction(reactions: [ReactionCountDTO(kind: .love, count: 1)], myReaction: .love)
        let page = RecadoFeedPage(items: [otherRecado, recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        await transport.setSetReactionOutcome(.failure(status: 500))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.toggleReaction(recadoID: recado.id, kind: .laugh)

        guard case .loaded(let items) = sut.state, let item = items.first(where: { $0.id == recado.id }) else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(item.myReaction, .love, "falha reverte exatamente ao emoji ativo anterior")
        XCTAssertEqual(item.reactions, [ReactionCountDTO(kind: .love, count: 1)], "falha reverte exatamente às contagens anteriores")
        XCTAssertEqual(sut.actionErrorMessage, FMCopy.muralReactionErrorMessage)

        let untouchedItem = items.first(where: { $0.id == otherRecado.id })
        XCTAssertEqual(untouchedItem?.reactions, otherRecado.reactions, "a reversão preserva o resto da lista")
    }

    func testConcurrentTogglesOnSameRecadoEndUpConsistentWithLastServerResponse() async {
        let recado = makeRecadoWithReaction()
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let firstResponse = RecadoReactionSummaryDTO(reactions: [ReactionCountDTO(kind: .love, count: 1)], myReaction: .love)
        let lastResponse = RecadoReactionSummaryDTO(reactions: [ReactionCountDTO(kind: .laugh, count: 1)], myReaction: .laugh)
        let gated = MuralFeedReactionGatedTransport(page: page, responses: [firstResponse, lastResponse])
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: gated, baseURL: url()))
        await sut.load()

        let task1 = Task { await sut.toggleReaction(recadoID: recado.id, kind: .love) }
        var attempts = 0
        while await gated.waitingIndexes.count < 1, attempts < 10_000 {
            await Task.yield()
            attempts += 1
        }
        let task2 = Task { await sut.toggleReaction(recadoID: recado.id, kind: .laugh) }
        attempts = 0
        while await gated.waitingIndexes.count < 2, attempts < 10_000 {
            await Task.yield()
            attempts += 1
        }

        // A última resposta do servidor a chegar (index 1) é a que deve valer no final —
        // libera a chamada 0 primeiro, depois a 1, para a 1 ser a última a resolver.
        await gated.release(callIndex: 0)
        await Task.yield()
        await gated.release(callIndex: 1)
        await task1.value
        await task2.value

        guard case .loaded(let items) = sut.state, let item = items.first(where: { $0.id == recado.id }) else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(item.reactions, lastResponse.reactions, "estado final consistente com a última resposta do servidor")
        XCTAssertEqual(item.myReaction, lastResponse.myReaction)
    }

    func testReloadFromTopAfterReactionShowsServerSummaryWithNoPendingOptimisticState() async {
        let recado = makeRecadoWithReaction(reactions: [ReactionCountDTO(kind: .love, count: 1)], myReaction: .love)
        let page = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        await transport.setSetReactionOutcome(
            .success(RecadoReactionSummaryDTO(reactions: [ReactionCountDTO(kind: .laugh, count: 1)], myReaction: .laugh))
        )
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()
        await sut.toggleReaction(recadoID: recado.id, kind: .laugh)

        let refreshedFromServer = RecadoDTO(
            id: recado.id, authorID: recado.authorID, authorDisplayName: recado.authorDisplayName,
            isMine: recado.isMine, text: recado.text, sequence: recado.sequence, createdAt: recado.createdAt,
            updatedAt: recado.updatedAt, photos: recado.photos, mentions: recado.mentions,
            reactions: [ReactionCountDTO(kind: .laugh, count: 1)], myReaction: .laugh,
            commentCount: recado.commentCount, latestComments: recado.latestComments
        )
        await transport.setFirstPage(.page(RecadoFeedPage(items: [refreshedFromServer], nextCursor: nil)))

        await sut.reloadFromTop()

        guard case .loaded(let items) = sut.state, let item = items.first(where: { $0.id == recado.id }) else {
            return XCTFail("esperava .loaded")
        }
        XCTAssertEqual(item.reactions, [ReactionCountDTO(kind: .laugh, count: 1)])
        XCTAssertEqual(item.myReaction, .laugh)
    }

    // MARK: Bloco de fixados (D-14, plano 02-12 Task 2)

    private func makePinnedRecado(
        sequence: Int64, pinnedAt: Date = Date(), photos: [RecadoPhotoRefDTO] = []
    ) -> RecadoDTO {
        makeRecado(sequence: sequence, photos: photos, pinnedAt: pinnedAt, canPin: true, canArchive: true)
    }

    func testLoadFirstPageFillsPinnedBlockAndStreamSeparately() async {
        let pinned = makePinnedRecado(sequence: 5)
        let streamItems = [makeRecado(sequence: 3), makeRecado(sequence: 2)]
        let page = RecadoFeedPage(items: streamItems, nextCursor: nil, pinned: [pinned])
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        XCTAssertEqual(sut.pinnedItems.map(\.id), [pinned.id], "o bloco vem do campo pinned da página")
        XCTAssertEqual(sut.items.map(\.id), streamItems.map(\.id), "o fluxo fica só com o restante")
    }

    func testLoadNextPageDoesNotOverwritePinnedBlockWithEmptyLaterPageBlock() async {
        let pinned = makePinnedRecado(sequence: 9)
        let firstPage = RecadoFeedPage(items: [makeRecado(sequence: 2)], nextCursor: 1, pinned: [pinned])
        // Páginas seguintes vêm com bloco vazio por contrato do servidor (plano 02-11).
        let secondPage = RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage), cursoredPages: [1: .page(secondPage)])
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.loadNextPage()

        XCTAssertEqual(sut.pinnedItems.map(\.id), [pinned.id], "a página seguinte nunca apaga o bloco no meio da rolagem")
    }

    func testReloadFromTopDiscardsAndRepopulatesPinnedBlock() async {
        let pinnedA = makePinnedRecado(sequence: 9)
        let firstPage = RecadoFeedPage(items: [makeRecado(sequence: 2)], nextCursor: nil, pinned: [pinnedA])
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()
        XCTAssertEqual(sut.pinnedItems.map(\.id), [pinnedA.id])

        let pinnedB = makePinnedRecado(sequence: 8)
        await transport.setFirstPage(.page(RecadoFeedPage(items: [], nextCursor: nil, pinned: [pinnedB])))
        await sut.reloadFromTop()

        XCTAssertEqual(sut.pinnedItems.map(\.id), [pinnedB.id], "recarregar do topo descarta e repopula o bloco")
    }

    func testLoadWithNoPinnedInResponseLeavesPinnedItemsEmpty() async {
        let page = RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        XCTAssertTrue(sut.pinnedItems.isEmpty, "sem fixado na resposta, bloco vazio — nenhum enfeite")
    }

    func testFirstPagePhotoURLsBatchIncludesPinnedBlockRecadosInSingleCall() async {
        let pinnedWithPhoto = makePinnedRecado(sequence: 9, photos: [RecadoPhotoRefDTO(id: UUID(), position: 0)])
        let streamWithPhoto = makeRecado(sequence: 2, photos: [RecadoPhotoRefDTO(id: UUID(), position: 0)])
        let page = RecadoFeedPage(items: [streamWithPhoto, makeRecado(sequence: 1)], nextCursor: nil, pinned: [pinnedWithPhoto])
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))

        await sut.load()

        let photoURLsCallCount = await transport.photoURLsCallCount
        XCTAssertEqual(photoURLsCallCount, 1, "continua sendo UMA chamada em lote, com a união das duas listas")
        let requestedIDs = await transport.photoURLsRequestedIDs.last
        XCTAssertEqual(
            Set(requestedIDs ?? []), Set([streamWithPhoto.id, pinnedWithPhoto.id]),
            "sem a união, cartão fixado com foto renderiza carrossel vazio"
        )
    }

    /// A regressão mais provável desta onda: o recado fixado não está em `items`, e uma
    /// busca que olha só a lista paginada tornaria o toque de reação num cartão do bloco um
    /// não-op silencioso.
    func testToggleReactionOnRecadoInPinnedBlockUpdatesThatRecadoNotSilentlyIgnored() async {
        let pinned = makePinnedRecado(sequence: 9)
        let page = RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil, pinned: [pinned])
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let serverSummary = RecadoReactionSummaryDTO(reactions: [ReactionCountDTO(kind: .love, count: 1)], myReaction: .love)
        await transport.setSetReactionOutcome(.success(serverSummary))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.toggleReaction(recadoID: pinned.id, kind: .love)

        let setReactionCallCount = await transport.setReactionCallCount
        XCTAssertEqual(setReactionCallCount, 1, "o toque no cartão fixado chama a rede — não é ignorado")
        XCTAssertEqual(sut.pinnedItems.first?.myReaction, .love, "o recado DO BLOCO foi atualizado")
        XCTAssertEqual(sut.pinnedItems.first?.reactions, serverSummary.reactions)
    }

    func testToggleReactionFailureOnPinnedBlockRecadoRestoresThatRecadoSummaryInBlock() async {
        var pinned = makePinnedRecado(sequence: 9)
        pinned.reactions = [ReactionCountDTO(kind: .love, count: 1)]
        pinned.myReaction = .love
        let page = RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil, pinned: [pinned])
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        await transport.setSetReactionOutcome(.failure(status: 500))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.toggleReaction(recadoID: pinned.id, kind: .laugh)

        XCTAssertEqual(sut.pinnedItems.first?.myReaction, .love, "falha reverte o resumo daquele recado no bloco")
        XCTAssertEqual(sut.pinnedItems.first?.reactions, [ReactionCountDTO(kind: .love, count: 1)])
        XCTAssertEqual(sut.actionErrorMessage, FMCopy.muralReactionErrorMessage)
        XCTAssertEqual(sut.actionErrorRecadoID, pinned.id)
    }

    // MARK: pin/unpin/archive (D-14/D-15, plano 02-12 Task 2)

    func testPinSuccessReloadsFromTop() async {
        let recado = makeRecado(sequence: 2, canPin: true)
        let firstPage = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        var pinnedVersion = recado
        pinnedVersion.pinnedAt = Date()
        await transport.setPinOutcome(.success(pinnedVersion))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        // A recarga pós-fixar deve buscar a primeira página de novo — programa a resposta
        // nova ANTES da ação, com o recado já dentro do bloco.
        await transport.setFirstPage(.page(RecadoFeedPage(items: [], nextCursor: nil, pinned: [pinnedVersion])))
        await sut.pin(recadoID: recado.id)

        let feedCallCount = await transport.callCount
        XCTAssertEqual(feedCallCount, 2, "fixar com sucesso recarrega do topo")
        XCTAssertEqual(sut.pinnedItems.map(\.id), [recado.id], "o cartão visivelmente entrou no bloco")
        XCTAssertTrue(sut.items.isEmpty)
        XCTAssertNil(sut.actionErrorMessage)
    }

    func testPinFailureSetsSharedActionErrorPointingAtRecadoWithoutReloadingOrEmptying() async {
        let recado = makeRecado(sequence: 2, canPin: true)
        let firstPage = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        await transport.setPinOutcome(.failure(status: 403))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.pin(recadoID: recado.id)

        XCTAssertEqual(sut.actionErrorMessage, FMCopy.muralMenuActionErrorMessage)
        XCTAssertEqual(sut.actionErrorRecadoID, recado.id, "a mensagem aponta o recado afetado")
        let feedCallCount = await transport.callCount
        XCTAssertEqual(feedCallCount, 1, "falha não recarrega")
        XCTAssertEqual(sut.items.map(\.id), [recado.id], "falha não esvazia a lista")
    }

    func testUnpinSuccessReloadsFromTop() async {
        let pinned = makePinnedRecado(sequence: 9)
        let firstPage = RecadoFeedPage(items: [], nextCursor: nil, pinned: [pinned])
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        var unpinnedVersion = pinned
        unpinnedVersion.pinnedAt = nil
        await transport.setUnpinOutcome(.success(unpinnedVersion))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await transport.setFirstPage(.page(RecadoFeedPage(items: [unpinnedVersion], nextCursor: nil)))
        await sut.unpin(recadoID: pinned.id)

        let feedCallCount = await transport.callCount
        XCTAssertEqual(feedCallCount, 2, "desafixar com sucesso recarrega do topo")
        XCTAssertTrue(sut.pinnedItems.isEmpty, "o cartão visivelmente saiu do bloco")
        XCTAssertEqual(sut.items.map(\.id), [pinned.id], "e voltou ao fluxo")
    }

    func testUnpinFailureSetsSharedActionErrorWithoutReloading() async {
        let pinned = makePinnedRecado(sequence: 9)
        let firstPage = RecadoFeedPage(items: [], nextCursor: nil, pinned: [pinned])
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        await transport.setUnpinOutcome(.failure(status: 500))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.unpin(recadoID: pinned.id)

        XCTAssertEqual(sut.actionErrorMessage, FMCopy.muralMenuActionErrorMessage)
        XCTAssertEqual(sut.actionErrorRecadoID, pinned.id)
        let feedCallCount = await transport.callCount
        XCTAssertEqual(feedCallCount, 1, "falha não recarrega")
        XCTAssertEqual(sut.pinnedItems.map(\.id), [pinned.id], "o bloco fica exatamente como estava")
    }

    func testArchiveSuccessRemovesRecadoFromStreamThenReloadsFromTop() async {
        let recado = makeRecado(sequence: 2, canArchive: true)
        let other = makeRecado(sequence: 1)
        let firstPage = RecadoFeedPage(items: [recado, other], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        await transport.setArchiveOutcome(.success(recado))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await transport.setFirstPage(.page(RecadoFeedPage(items: [other], nextCursor: nil)))
        await sut.archive(recadoID: recado.id)

        let feedCallCount = await transport.callCount
        XCTAssertEqual(feedCallCount, 2, "arquivar com sucesso recarrega do topo depois da remoção local")
        XCTAssertEqual(sut.items.map(\.id), [other.id], "o recado arquivado saiu do fluxo")
        XCTAssertNil(sut.actionErrorMessage)
    }

    func testArchiveSuccessRemovesRecadoFromPinnedBlock() async {
        let pinned = makePinnedRecado(sequence: 9)
        let firstPage = RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil, pinned: [pinned])
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        await transport.setArchiveOutcome(.success(pinned))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await transport.setFirstPage(.page(RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil)))
        await sut.archive(recadoID: pinned.id)

        XCTAssertTrue(sut.pinnedItems.isEmpty, "arquivar remove o recado da lista em que ele estava — o bloco")
        let feedCallCount = await transport.callCount
        XCTAssertEqual(feedCallCount, 2)
    }

    func testArchiveSuccessRemovesCardLocallyBeforeReloadResolves() async {
        let recado = makeRecado(sequence: 2, canArchive: true)
        let other = makeRecado(sequence: 1)
        let firstPage = RecadoFeedPage(items: [recado, other], nextCursor: nil)
        let reloadPage = RecadoFeedPage(items: [other], nextCursor: nil)
        let gated = MuralFeedArchiveGatedTransport(firstPage: firstPage, reloadPage: reloadPage, archiveResponse: recado)
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: gated, baseURL: url()))
        await sut.load()

        let task = Task { await sut.archive(recadoID: recado.id) }
        var attempts = 0
        while await !gated.isReloadWaiting, attempts < 10_000 {
            await Task.yield()
            attempts += 1
        }
        guard await gated.isReloadWaiting else {
            await gated.release()
            await task.value
            return XCTFail("a recarga nunca ficou em voo — archive não recarregou como esperado")
        }

        // Com a recarga ainda em voo, a remoção local já aconteceu — é o que dá a animação
        // no momento do toque, e não só quando a resposta chegar.
        XCTAssertEqual(sut.items.map(\.id), [other.id], "remoção local antes da recarga resolver")

        await gated.release()
        await task.value
        XCTAssertEqual(sut.items.map(\.id), [other.id])
    }

    func testArchiveFailureRemovesNothingFromEitherListAndSetsSharedError() async {
        let pinned = makePinnedRecado(sequence: 9)
        let recado = makeRecado(sequence: 2, canArchive: true)
        let firstPage = RecadoFeedPage(items: [recado], nextCursor: nil, pinned: [pinned])
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        await transport.setArchiveOutcome(.failure(status: 500))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()

        await sut.archive(recadoID: recado.id)

        XCTAssertEqual(sut.items.map(\.id), [recado.id], "falha não remove nada do fluxo")
        XCTAssertEqual(sut.pinnedItems.map(\.id), [pinned.id], "falha não remove nada do bloco")
        XCTAssertEqual(sut.actionErrorMessage, FMCopy.muralMenuActionErrorMessage)
        XCTAssertEqual(sut.actionErrorRecadoID, recado.id)
        let feedCallCount = await transport.callCount
        XCTAssertEqual(feedCallCount, 1, "falha não recarrega")
    }

    func testConcurrentArchiveCallsOnSameRecadoLeaveStateConsistentWithLastServerResponse() async {
        let recado = makeRecado(sequence: 2, canArchive: true)
        let other = makeRecado(sequence: 1)
        let firstPage = RecadoFeedPage(items: [recado, other], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        await transport.setArchiveOutcome(.success(recado))
        let sut = MuralFeedViewModel(apiClient: APIClient(transport: transport, baseURL: url()))
        await sut.load()
        await transport.setFirstPage(.page(RecadoFeedPage(items: [other], nextCursor: nil)))

        async let first: Void = sut.archive(recadoID: recado.id)
        async let second: Void = sut.archive(recadoID: recado.id)
        _ = await (first, second)

        // Duas chamadas concorrentes: a segunda remoção local encontra o recado já ausente
        // (localizador devolve nil) e não corrompe índice nenhum; o estado final é o da
        // última resposta do servidor.
        XCTAssertEqual(sut.items.map(\.id), [other.id], "estado final consistente com a última resposta do servidor")
        XCTAssertEqual(Set(sut.items.map(\.id)).count, sut.items.count, "nenhuma remoção de índice errado")
    }

    // MARK: Reconciliação do lembrete local (D-16, plano 02-15)

    private func makeReminderTestPair(
        transport: MuralFeedStubTransport
    ) -> (MuralFeedViewModel, MuralFeedFakeNotificationCenter) {
        let center = MuralFeedFakeNotificationCenter()
        let sut = MuralFeedViewModel(
            apiClient: APIClient(transport: transport, baseURL: url()),
            reminderScheduler: RecadoReminderScheduler(center: center)
        )
        return (sut, center)
    }

    func testLoadReconcilesRemindersWithStreamAndPinnedBlockTogether() async {
        let futureEvent = Date().addingTimeInterval(86_400)
        let streamRecado = makeRecado(sequence: 2, eventAt: futureEvent, remindOffsetSeconds: 900)
        let pinnedRecado = makeRecado(
            sequence: 9, pinnedAt: Date(), canPin: true,
            eventAt: futureEvent, remindOffsetSeconds: 300
        )
        let page = RecadoFeedPage(items: [streamRecado], nextCursor: nil, pinned: [pinnedRecado])
        let transport = MuralFeedStubTransport(firstPage: .page(page))
        let (sut, center) = makeReminderTestPair(transport: transport)

        await sut.load()

        XCTAssertEqual(
            Set(center.scheduledRequests.map(\.identifier)),
            Set([
                RecadoReminderScheduler.requestIdentifier(for: streamRecado.id),
                RecadoReminderScheduler.requestIdentifier(for: pinnedRecado.id),
            ]),
            "a carga inicial reconcilia fluxo E bloco de fixados juntos — um fixado com lembrete não fica sem agendamento"
        )
    }

    func testLoadNextPageReconcilesRemindersOnlyWithNewPageRecados() async {
        let futureEvent = Date().addingTimeInterval(86_400)
        let firstItem = makeRecado(sequence: 2, eventAt: futureEvent, remindOffsetSeconds: 900)
        let firstPage = RecadoFeedPage(items: [firstItem], nextCursor: 1)
        let secondItem = makeRecado(sequence: 1, eventAt: futureEvent, remindOffsetSeconds: 300)
        let secondPage = RecadoFeedPage(items: [secondItem], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage), cursoredPages: [1: .page(secondPage)])
        let (sut, center) = makeReminderTestPair(transport: transport)
        await sut.load()
        let scheduledAfterLoad = center.scheduledRequests.count

        await sut.loadNextPage()

        XCTAssertEqual(scheduledAfterLoad, 1, "pré-condição: a carga inicial agendou o item da primeira página")
        XCTAssertEqual(center.scheduledRequests.count, 2, "a próxima página só reconcilia os itens novos")
        XCTAssertEqual(
            center.scheduledRequests.last?.identifier,
            RecadoReminderScheduler.requestIdentifier(for: secondItem.id)
        )
    }

    func testInsertLocallyReconcilesReminderOfInsertedRecado() async {
        let firstPage = RecadoFeedPage(items: [makeRecado(sequence: 2)], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        let (sut, center) = makeReminderTestPair(transport: transport)
        await sut.load()
        XCTAssertTrue(center.scheduledRequests.isEmpty, "pré-condição: a primeira página não tinha lembrete")

        let newRecado = makeRecado(
            sequence: 3, text: "Recém publicado",
            eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 0
        )
        await sut.insertLocally(newRecado)

        XCTAssertEqual(
            center.scheduledRequests.map(\.identifier),
            [RecadoReminderScheduler.requestIdentifier(for: newRecado.id)],
            "o recado recém-postado agenda no aparelho do autor — o autor é membro da casa como qualquer outro"
        )
    }

    func testArchiveCancelsPendingReminderOfArchivedRecadoOnThisDevice() async {
        let recado = makeRecado(
            sequence: 2, canArchive: true,
            eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900
        )
        let firstPage = RecadoFeedPage(items: [recado], nextCursor: nil)
        let transport = MuralFeedStubTransport(firstPage: .page(firstPage))
        await transport.setArchiveOutcome(.success(recado))
        let (sut, center) = makeReminderTestPair(transport: transport)
        await sut.load()
        let identifier = RecadoReminderScheduler.requestIdentifier(for: recado.id)
        XCTAssertEqual(center.pendingRequests.map(\.identifier), [identifier], "pré-condição: a carga agendou o lembrete")
        await transport.setFirstPage(.page(RecadoFeedPage(items: [], nextCursor: nil)))

        await sut.archive(recadoID: recado.id)

        XCTAssertTrue(center.removedIdentifiers.contains(identifier), "arquivar remove o lembrete pendente deste aparelho")
        XCTAssertTrue(center.pendingRequests.isEmpty)
    }

    // MARK: Poda pelo conjunto vivo (A10)

    /// Pendente com gatilho de calendário daqui a `seconds` — o lembrete que este aparelho
    /// agendou ao ver o recado num lote anterior.
    private func pendingReminder(for recadoID: UUID, firesIn seconds: TimeInterval = 86_400) -> UNNotificationRequest {
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: Date().addingTimeInterval(seconds)
        )
        return UNNotificationRequest(
            identifier: RecadoReminderScheduler.requestIdentifier(for: recadoID),
            content: UNMutableNotificationContent(),
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }

    func testLoadCancelsPendingReminderOfRecadoTheServerNoLongerReportsAndKeepsTheRest() async {
        let goneID = UUID()      // apagado ou arquivado em outro aparelho
        let offPageID = UUID()   // vivo, só não veio nesta página
        let inBatch = makeRecado(sequence: 2, eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900)
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [inBatch], nextCursor: nil)))
        await transport.setActiveRemindersOutcome(.success([offPageID, inBatch.id]))
        let (sut, center) = makeReminderTestPair(transport: transport)
        center.pendingRequests = [pendingReminder(for: goneID), pendingReminder(for: offPageID)]

        await sut.load()
        await sut.pruneTask?.value

        XCTAssertEqual(
            center.removedIdentifiers, [RecadoReminderScheduler.requestIdentifier(for: goneID)],
            "só sai o lembrete do recado que o servidor não reconhece mais"
        )
        XCTAssertEqual(
            Set(center.pendingRequests.map(\.identifier)),
            Set([offPageID, inBatch.id].map(RecadoReminderScheduler.requestIdentifier(for:))),
            "o recado que só não veio nesta página continua com lembrete"
        )
        let asked = await transport.activeRemindersRequestedIDs
        XCTAssertEqual(asked.count, 1, "uma consulta por carga")
        XCTAssertEqual(Set(asked.first ?? []), Set([goneID, offPageID, inBatch.id]))
    }

    func testLoadKeepsEveryPendingReminderWhenTheLiveSetLookupFails() async {
        let goneID = UUID()
        let offPageID = UUID()
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [], nextCursor: nil)))
        // Sem programar a rota: o transporte responde 500.
        let (sut, center) = makeReminderTestPair(transport: transport)
        center.pendingRequests = [pendingReminder(for: goneID), pendingReminder(for: offPageID)]

        await sut.load()
        await sut.pruneTask?.value

        XCTAssertTrue(center.removedIdentifiers.isEmpty, "falha na consulta nunca apaga lembrete")
        XCTAssertEqual(
            Set(center.pendingRequests.map(\.identifier)),
            Set([goneID, offPageID].map(RecadoReminderScheduler.requestIdentifier(for:)))
        )
        let asked = await transport.activeRemindersRequestedIDs
        XCTAssertEqual(asked.count, 1, "a consulta saiu e falhou — não foi só pulada")
        guard case .loaded = sut.state else { return XCTFail("a falha da poda não põe o feed em erro") }
    }

    func testLoadWithoutPendingRemindersMakesNoLiveSetLookup() async {
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil)))
        await transport.setActiveRemindersOutcome(.success([]))
        let (sut, _) = makeReminderTestPair(transport: transport)

        await sut.load()
        await sut.pruneTask?.value

        let asked = await transport.activeRemindersRequestedIDs
        XCTAssertTrue(asked.isEmpty, "sem lembrete pendente não há consulta")
    }

    /// A poda corre fora do retorno de `load()`: com a consulta do conjunto vivo presa no
    /// servidor, a carga já volta com o feed carregado (o indicador do puxar para atualizar
    /// não espera a consulta extra). Espera com prazo: se `load()` passar a aguardar a
    /// poda, o teste falha em vez de travar a suíte.
    func testLoadReturnsWhileTheLiveSetLookupIsStillInFlight() async {
        let goneID = UUID()
        let identifier = RecadoReminderScheduler.requestIdentifier(for: goneID)
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [makeRecado(sequence: 1)], nextCursor: nil)))
        await transport.setActiveRemindersOutcome(.success([]))
        await transport.holdActiveReminders()
        let (sut, center) = makeReminderTestPair(transport: transport)
        center.pendingRequests = [pendingReminder(for: goneID)]

        let loadFinished = MuralFeedCompletionFlag()
        let load = Task {
            await sut.load()
            loadFinished.isDone = true
        }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while ContinuousClock.now < deadline {
            let lookupWaiting = await transport.isActiveRemindersWaiting
            if loadFinished.isDone, lookupWaiting { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        guard loadFinished.isDone else {
            await transport.releaseActiveReminders()
            await load.value
            await sut.pruneTask?.value
            return XCTFail("load() só voltou depois da resposta da poda — a carga passou a esperar a consulta extra")
        }
        guard await transport.isActiveRemindersWaiting else {
            await transport.releaseActiveReminders()
            await sut.pruneTask?.value
            return XCTFail("a consulta do conjunto vivo nunca saiu depois da carga")
        }

        guard case .loaded = sut.state else {
            await transport.releaseActiveReminders()
            await sut.pruneTask?.value
            return XCTFail("a carga volta com o feed carregado enquanto a poda espera")
        }
        XCTAssertTrue(center.removedIdentifiers.isEmpty, "com a consulta presa, nada foi podado ainda")

        await transport.releaseActiveReminders()
        await sut.pruneTask?.value

        XCTAssertEqual(center.removedIdentifiers, [identifier], "liberada a consulta, a poda remove o lembrete do recado que sumiu")
        XCTAssertTrue(center.pendingRequests.isEmpty)
    }

    /// A entrada da volta do app para a frente (`MuralFeedView`, `scenePhase` → `.active`):
    /// só a poda, sem carga do feed.
    func testPruneOnItsOwnRemovesGoneReminderWithoutTouchingTheFeed() async {
        let goneID = UUID()
        let liveID = UUID()
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [], nextCursor: nil)))
        await transport.setActiveRemindersOutcome(.success([liveID]))
        let (sut, center) = makeReminderTestPair(transport: transport)
        center.pendingRequests = [pendingReminder(for: goneID), pendingReminder(for: liveID)]

        await sut.pruneOrphanReminders()

        XCTAssertEqual(center.removedIdentifiers, [RecadoReminderScheduler.requestIdentifier(for: goneID)])
        XCTAssertEqual(
            center.pendingRequests.map(\.identifier), [RecadoReminderScheduler.requestIdentifier(for: liveID)],
            "o recado vivo continua com lembrete"
        )
        let feedCalls = await transport.callCount
        XCTAssertEqual(feedCalls, 0, "a poda da volta ao app não recarrega o feed")
        let asked = await transport.activeRemindersRequestedIDs
        XCTAssertEqual(asked.count, 1)
    }

    /// A conta deixa de valer neste aparelho (sair, sessão vencida, fim da casa) enquanto a
    /// consulta está a caminho, e a sessão seguinte volta a agendar o mesmo recado: a resposta
    /// que chega depois é da sessão anterior e não poda nada.
    func testPruneAnswerThatArrivesAfterTheAccountWasClearedRemovesNothing() async {
        let recadoID = UUID()
        let identifier = RecadoReminderScheduler.requestIdentifier(for: recadoID)
        let transport = MuralFeedStubTransport(firstPage: .page(RecadoFeedPage(items: [], nextCursor: nil)))
        await transport.setActiveRemindersOutcome(.success([]))
        await transport.holdActiveReminders()
        let (sut, center) = makeReminderTestPair(transport: transport)
        center.pendingRequests = [pendingReminder(for: recadoID)]

        let prune = Task { await sut.pruneOrphanReminders() }
        var attempts = 0
        while await !transport.isActiveRemindersWaiting, attempts < 10_000 {
            await Task.yield()
            attempts += 1
        }
        guard await transport.isActiveRemindersWaiting else {
            await transport.releaseActiveReminders()
            await prune.value
            return XCTFail("a consulta nunca ficou em voo")
        }

        // Fim da conta (outra instância do agendador, como a da sessão) e, na sessão
        // seguinte, o mesmo recado volta a ter lembrete pendente.
        await RecadoReminderScheduler(center: center).clearAccountNotifications()
        center.pendingRequests = [pendingReminder(for: recadoID)]
        let removedBeforeAnswer = center.removedIdentifiers

        await transport.releaseActiveReminders()
        await prune.value

        XCTAssertEqual(center.removedIdentifiers, removedBeforeAnswer, "a resposta da sessão anterior não remove nada")
        XCTAssertEqual(center.pendingRequests.map(\.identifier), [identifier])
    }

    /// Corrida da resposta atrasada: a consulta sai quando o recado ainda está arquivado (o
    /// servidor não o devolve), e, enquanto ela está a caminho, o recado volta (desarquivado)
    /// e uma reconciliação mais nova o agenda de novo. A resposta antiga não pode cancelar
    /// esse lembrete — mas continua podando o recado que ninguém reconciliou desde a saída.
    func testLatePruneAnswerKeepsReminderOfRecadoReconciledAfterTheLookupLeft() async {
        let goneID = UUID()
        let goneIdentifier = RecadoReminderScheduler.requestIdentifier(for: goneID)
        let returning = makeRecado(sequence: 1, eventAt: Date().addingTimeInterval(86_400), remindOffsetSeconds: 900)
        let returningIdentifier = RecadoReminderScheduler.requestIdentifier(for: returning.id)
        let transport = MuralFeedStubTransport(
            firstPage: .page(RecadoFeedPage(items: [makeRecado(sequence: 3)], nextCursor: 2)),
            cursoredPages: [2: .page(RecadoFeedPage(items: [returning], nextCursor: nil))]
        )
        let (sut, center) = makeReminderTestPair(transport: transport)
        // Carga inicial com a consulta em falha (padrão do transporte): não poda nada.
        await sut.load()
        await sut.pruneTask?.value

        center.pendingRequests = [pendingReminder(for: goneID), pendingReminder(for: returning.id)]
        // No instante da consulta, nenhum dos dois está vivo no servidor.
        await transport.setActiveRemindersOutcome(.success([]))
        await transport.holdActiveReminders()
        let prune = Task { await sut.pruneOrphanReminders() }
        var attempts = 0
        while await !transport.isActiveRemindersWaiting, attempts < 10_000 {
            await Task.yield()
            attempts += 1
        }
        guard await transport.isActiveRemindersWaiting else {
            await transport.releaseActiveReminders()
            await prune.value
            return XCTFail("a consulta nunca ficou em voo")
        }

        // Com a consulta presa: o recado volta e é reconciliado pela página seguinte.
        await sut.loadNextPage()
        XCTAssertEqual(
            Set(center.pendingRequests.map(\.identifier)), Set([goneIdentifier, returningIdentifier]),
            "pré-condição: a reconciliação nova deixou o lembrete do recado que voltou"
        )

        await transport.releaseActiveReminders()
        await prune.value

        XCTAssertFalse(
            center.removedIdentifiers.contains(returningIdentifier),
            "a resposta antiga não cancela o lembrete de recado reconciliado depois de a consulta sair"
        )
        XCTAssertEqual(
            center.pendingRequests.map(\.identifier), [returningIdentifier],
            "o recado que voltou fica com lembrete; o que ninguém reconciliou é podado"
        )
        XCTAssertTrue(center.removedIdentifiers.contains(goneIdentifier))
    }
}
