import XCTest
@testable import PangyiCore

final class RussianToolsEngineTests: XCTestCase {
    func testPalladiusNameTransliteration() {
        XCTAssertEqual(RussianToolsEngine.transliteratePinyinName("Li Ming"), "Ли Мин")
        XCTAssertEqual(RussianToolsEngine.transliteratePinyinName("Wang Fang"), "Ван Фан")
    }

    func testSyllablesAndRoughIPA() {
        let syl = RussianToolsEngine.splitSyllables("молоко\u{0301}")
        XCTAssertEqual(syl.count, 3)
        let ipa = RussianToolsEngine.roughIPA("молоко\u{0301}")
        XCTAssertTrue(ipa.contains("ˈo"))
        XCTAssertTrue(ipa.contains("ɐ"))
    }

    func testTypingEvaluationAndReferenceTables() {
        let partial = RussianToolsEngine.evaluateTyping(target: "привет", typed: "прив")
        XCTAssertEqual(partial.matchedPrefixCount, 4)
        XCTAssertEqual(partial.accuracyPercent, 100)
        XCTAssertFalse(partial.isComplete)

        let complete = RussianToolsEngine.evaluateTyping(target: "привет", typed: "привет")
        XCTAssertTrue(complete.isComplete)
        XCTAssertEqual(complete.accuracyPercent, 100)

        XCTAssertGreaterThanOrEqual(RussianToolsEngine.cursiveConfusions.count, 6)
        XCTAssertGreaterThanOrEqual(RussianToolsEngine.commonChineseSurnames.count, 16)
        XCTAssertGreaterThanOrEqual(RussianToolsEngine.phoneticReductionExamples.count, 5)
    }

    func testDialectWordComparisonsHasEightDistinctWords() {
        let list = RussianToolsEngine.dialectWordComparisons
        XCTAssertEqual(list.count, 8)
        XCTAssertEqual(Set(list.map(\.id)).count, 8)
        for item in list {
            XCTAssertFalse(item.wordRu.isEmpty)
            XCTAssertFalse(item.standardReadZh.isEmpty)
            XCTAssertFalse(item.regionalReadZh.isEmpty)
        }
    }
}
