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

    func testExpandedResourcesDatasetCountsAndZeroExternalURLs() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/resources-samples.json"))
        let raw = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(raw.contains("http://"))
        XCTAssertFalse(raw.contains("https://"))
        let ds = try ResourcesSampleDataset.decode(from: data)
        XCTAssertGreaterThanOrEqual(ds.libraryTexts.count, 8)
        XCTAssertGreaterThanOrEqual(ds.podcastEpisodes.count, 6)
        XCTAssertGreaterThanOrEqual(ds.filmWords.count, 18)
        XCTAssertGreaterThanOrEqual(ds.videoDialogues.count, 6)
    }
}
