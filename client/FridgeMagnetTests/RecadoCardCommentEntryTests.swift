import XCTest
@testable import FridgeMagnet

/// A14: todo recado nasce sem comentário. O botão "Comentar" é desenhado sempre, sem regra;
/// estes testes cobrem só o que depende da contagem (prévia e link).
@MainActor
final class RecadoCardCommentEntryTests: XCTestCase {
    func testRecadoWithoutCommentsShowsNeitherPreviewNorCountLink() {
        let none = RecadoCard.commentAffordances(commentCount: 0)
        XCTAssertFalse(none.showsPreview, "sem comentário não há prévia: o único caminho para o primeiro é o botão")
        XCTAssertFalse(none.showsCountLink)
    }

    func testPreviewAndCountLinkKeepTheirRules() {
        XCTAssertEqual(
            RecadoCard.commentAffordances(commentCount: 1),
            .init(showsPreview: true, showsCountLink: false)
        )
        XCTAssertEqual(
            RecadoCard.commentAffordances(commentCount: 2),
            .init(showsPreview: true, showsCountLink: false)
        )
        XCTAssertEqual(
            RecadoCard.commentAffordances(commentCount: 3),
            .init(showsPreview: true, showsCountLink: true)
        )
    }

    func testCommentButtonCopyIsPortuguese() {
        XCTAssertEqual(FMCopy.muralRecadoCommentAction, "Comentar")
        XCTAssertEqual(FMCopy.muralRecadoCommentAccessibilityHint, "Abre o recado para ler e escrever comentários.")
    }
}
