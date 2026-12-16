import XCTest
@testable import PangyiCore

final class AssistLanguageEngineTests: XCTestCase {
    func testSyntaxAnalyzerIdentifiesPronounPrepositionAndVerb() {
        let tokens = RussianSyntaxAnalyzer.analyze("Я иду в университет")
        XCTAssertEqual(tokens.count, 4)
        XCTAssertTrue(tokens[0].roleZh.contains("人称代词"))
        XCTAssertTrue(tokens[2].roleZh.contains("前置词"))
    }

    func testWritingCheckerDetectsOrthographyAndPunctuation() {
        let issues = RussianWritingChecker.check("сегодня я жыву дома")
        let ids = Set(issues.map(\.id))
        XCTAssertTrue(ids.contains("cap-start"))
        XCTAssertTrue(ids.contains("end-punct"))
        XCTAssertTrue(ids.contains("ortho-жы"))
    }

    func testLocalTutorMatcherFindsMatchingTopic() {
        let items = [
            TutorQAItem(id: "1", keywords: ["六格", "падеж"], questionZh: "六格怎么用？", answerZh: "主格到前置格。", exampleRu: "Дом.", exampleZh: "房子。")
        ]
        XCTAssertEqual(LocalTutorMatcher.search(query: "六格", items: items).count, 1)
        XCTAssertEqual(LocalTutorMatcher.search(query: "不存在的词", items: items).count, 0)
    }

    func testWritingCheckerAutoFixAndSpacing() {
        let raw = "сегодня  я жыву , дома"
        let issues = RussianWritingChecker.check(raw)
        XCTAssertTrue(issues.contains(where: { $0.id == "space-before-punct" }))
        let fixed = RussianWritingChecker.autoFix(raw)
        XCTAssertEqual(fixed, "Сегодня я живу, дома.")
    }
}
