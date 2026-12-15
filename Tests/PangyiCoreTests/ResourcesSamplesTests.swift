import XCTest
@testable import PangyiCore

final class ResourcesSamplesTests: XCTestCase {
    func testFilmSampleWordCreatesDistinctFavoriteStudyItem() {
        let word = FilmSampleWord(
            id: "fw-1",
            wordRu: "договори\u{0301}лись",
            meaningZh: "说好了",
            sampleLineRu: "Договори\u{0301}лись!",
            sampleLineZh: "说好了！",
            tagZh: "旁译原创示例"
        )
        let item = word.makeFavoriteStudyItem()
        XCTAssertEqual(item.id, "word:resource:fw-1")
        XCTAssertEqual(item.russianText, "договорились")
        XCTAssertEqual(item.chineseMeaning, "说好了")
    }
}
