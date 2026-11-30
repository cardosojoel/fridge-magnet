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
}
