@testable import App
import XCTest

final class ObjectStorageClientTests: XCTestCase {
    /// A API S3 aceita no máximo 1000 chaves por pedido de remoção em lote. Uma casa com mais
    /// fotos que isso não pode virar um pedido recusado inteiro (A8).
    func testDeleteBatchesSplitAtTheStorageLimitKeepingOrder() {
        let keys = (0..<2501).map { "households/x/recados/y/\($0).jpg" }

        let batches = SotoS3ObjectStorageClient.deleteBatches(keys)

        XCTAssertEqual(SotoS3ObjectStorageClient.maxKeysPerDeleteRequest, 1000)
        XCTAssertEqual(batches.map(\.count), [1000, 1000, 501])
        XCTAssertEqual(batches.flatMap { $0 }, keys, "nenhuma chave some nem troca de ordem")
        XCTAssertEqual(SotoS3ObjectStorageClient.deleteBatches(Array(keys.prefix(1000))).count, 1)
        XCTAssertTrue(SotoS3ObjectStorageClient.deleteBatches([]).isEmpty, "lista vazia não vira pedido")
    }

    // MARK: Laço de `deleteObjects` (lote injetável, sem rede)

    private static let keys = (0..<2501).map { "households/x/recados/y/\($0).jpg" }

    /// Falha por chave volta na resposta sem lançar; o laço tem de somar as dos lotes e lançar.
    func testDeleteInBatchesThrowsTheSumOfFailuresFromEveryBatch() async {
        let failuresPerBatch = [2, 0, 3]
        var call = 0

        do {
            try await SotoS3ObjectStorageClient.deleteInBatches(Self.keys) { _ in
                defer { call += 1 }
                return failuresPerBatch[call]
            }
            XCTFail("falha parcial não pode voltar como sucesso")
        } catch let error as ObjectStorageDeleteError {
            XCTAssertEqual(error.failedCount, 5, "a soma das falhas de todos os lotes")
        } catch {
            XCTFail("erro inesperado: \(error)")
        }
    }

    /// Um lote com falha não interrompe os seguintes: todas as chaves são tentadas.
    func testDeleteInBatchesTriesEveryBatchEvenAfterAFailure() async {
        var attempted: [[String]] = []

        do {
            try await SotoS3ObjectStorageClient.deleteInBatches(Self.keys) { batch in
                attempted.append(batch)
                return attempted.count == 1 ? 1 : 0
            }
            XCTFail("a falha do primeiro lote tem de aparecer no fim")
        } catch let error as ObjectStorageDeleteError {
            XCTAssertEqual(error.failedCount, 1)
        } catch {
            XCTFail("erro inesperado: \(error)")
        }
        XCTAssertEqual(attempted.map(\.count), [1000, 1000, 501])
        XCTAssertEqual(attempted.flatMap { $0 }, Self.keys, "todas as chaves, em ordem, uma vez cada")
    }

    func testDeleteInBatchesReturnsWithoutErrorWhenNothingFails() async throws {
        var attempted = 0

        try await SotoS3ObjectStorageClient.deleteInBatches(Self.keys) { _ in
            attempted += 1
            return 0
        }
        try await SotoS3ObjectStorageClient.deleteInBatches([]) { _ in
            XCTFail("lista vazia não chama o lote")
            return 0
        }

        XCTAssertEqual(attempted, 3)
    }
}
