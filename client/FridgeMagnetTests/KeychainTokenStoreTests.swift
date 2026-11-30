import XCTest
@testable import FridgeMagnet

/// Contra o Keychain real do macOS (sem mock — `Security.framework` não tem um substituto
/// razoável para este contrato simples). `tearDown` limpa sempre, para nenhum teste vazar
/// estado para o próximo.
final class KeychainTokenStoreTests: XCTestCase {
    override func tearDown() {
        KeychainTokenStore.delete()
        super.tearDown()
    }

    func testReadWithNothingSavedReturnsNil() {
        KeychainTokenStore.delete()
        XCTAssertNil(KeychainTokenStore.read())
    }

    func testSaveThenReadReturnsExactlyTheSamePair() {
        let pair = TokenPair(accessToken: "access-123", refreshToken: "refresh-456")
        KeychainTokenStore.save(pair)
        XCTAssertEqual(KeychainTokenStore.read(), pair)
    }

    func testDeleteMakesReadReturnNil() {
        KeychainTokenStore.save(TokenPair(accessToken: "a", refreshToken: "b"))
        KeychainTokenStore.delete()
        XCTAssertNil(KeychainTokenStore.read())
    }

    func testSavingTwiceOverwritesRatherThanDuplicating() {
        KeychainTokenStore.save(TokenPair(accessToken: "first-access", refreshToken: "first-refresh"))
        KeychainTokenStore.save(TokenPair(accessToken: "second-access", refreshToken: "second-refresh"))

        XCTAssertEqual(
            KeychainTokenStore.read(),
            TokenPair(accessToken: "second-access", refreshToken: "second-refresh")
        )
    }

    func testDeletingWhenNothingSavedIsIdempotent() {
        KeychainTokenStore.delete()
        KeychainTokenStore.delete()
        XCTAssertNil(KeychainTokenStore.read())
    }

    func testReplaceOnlyWritesWhileTheSameSessionIsSaved() {
        let current = TokenPair(accessToken: "a1", refreshToken: "r1")
        let renewed = TokenPair(accessToken: "a2", refreshToken: "r2")
        KeychainTokenStore.save(current)

        XCTAssertFalse(KeychainTokenStore.replace(ifRefreshTokenIs: "outro", with: renewed))
        XCTAssertEqual(KeychainTokenStore.read(), current, "sessão diferente: nada muda")

        XCTAssertTrue(KeychainTokenStore.replace(ifRefreshTokenIs: "r1", with: renewed))
        XCTAssertEqual(KeychainTokenStore.read(), renewed)

        KeychainTokenStore.delete()
        XCTAssertFalse(KeychainTokenStore.replace(ifRefreshTokenIs: "r2", with: current))
        XCTAssertNil(KeychainTokenStore.read(), "sessão que sumiu não volta")
    }

    func testConditionalDeleteOnlyRemovesTheSameSession() {
        let current = TokenPair(accessToken: "a1", refreshToken: "r1")
        KeychainTokenStore.save(current)

        XCTAssertFalse(KeychainTokenStore.delete(ifRefreshTokenIs: "outro"))
        XCTAssertEqual(KeychainTokenStore.read(), current)

        XCTAssertTrue(KeychainTokenStore.delete(ifRefreshTokenIs: "r1"))
        XCTAssertNil(KeychainTokenStore.read())
        XCTAssertFalse(KeychainTokenStore.delete(ifRefreshTokenIs: "r1"))
    }

    func testTakeReturnsTheSavedPairAndLeavesNothing() {
        let pair = TokenPair(accessToken: "a1", refreshToken: "r1")
        KeychainTokenStore.save(pair)

        XCTAssertEqual(KeychainTokenStore.take(), pair)
        XCTAssertNil(KeychainTokenStore.read())
        XCTAssertNil(KeychainTokenStore.take())
    }
}
