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

    func testAssistDatasetHasFourTurnDialoguesAndFortyTutorKeywords() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/assist-course.json"))
        let dataset = try AssistCourseDataset.decode(from: data)
        XCTAssertGreaterThanOrEqual(dataset.dialoguePrompts.count, 8)
        for prompt in dataset.dialoguePrompts {
            XCTAssertGreaterThanOrEqual(prompt.allTurns.count, 4, "Expected at least 4 turns for \(prompt.id)")
        }
        let keywordCount = Set(dataset.tutorQA.flatMap(\.keywords)).count
        XCTAssertGreaterThanOrEqual(keywordCount, 40)
    }

    func testWritingCheckerSuggestFixesAndCommaSpace() {
        let raw = "сегодня,я жыву дома"
        let suggestions = RussianWritingChecker.suggestFixes(raw)
        XCTAssertTrue(suggestions.contains(where: { $0.id == "fix-cap-start" }))
        XCTAssertTrue(suggestions.contains(where: { $0.id == "fix-comma-space" }))
        XCTAssertTrue(suggestions.contains(where: { $0.id == "fix-ortho-жы" }))
        XCTAssertTrue(suggestions.contains(where: { $0.id == "fix-end-period" }))
        XCTAssertEqual(RussianWritingChecker.autoFix(raw), "Сегодня, я живу дома.")
    }

    func testLocalTranslationAlternativesEngineProducesFourTones() {
        let variants = LocalTranslationAlternativesEngine.buildLocalVariants(
            sourceText: "Привет, спасибо!",
            literalTranslation: "你好，谢谢！"
        )
        XCTAssertEqual(variants.count, 4)
        XCTAssertEqual(Set(variants.map(\.tone)), Set(LocalTranslationTone.allCases))
        XCTAssertTrue(variants.first(where: { $0.tone == .formal })?.text.contains("您好") == true)
    }

    func testSlavicComparisonIncludesSixEastSlavicPhrasesWithUkAndBe() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/assist-course.json"))
        let dataset = try AssistCourseDataset.decode(from: data)
        let eastSlavic = dataset.slavicPhrases.filter {
            ($0.uk?.isEmpty == false) && ($0.be?.isEmpty == false)
        }
        XCTAssertGreaterThanOrEqual(eastSlavic.count, 6)
    }

    func testTutorHistoryStoreKeepsMaxTwentyNewestFirstAndClears() {
        let suiteName = "pangyi.tutor.history.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        for i in 1...25 {
            _ = TutorHistoryStore.record(query: "问题 \(i)", defaults: defaults)
        }
        let loaded = TutorHistoryStore.load(defaults: defaults)
        XCTAssertEqual(loaded.count, 20)
        XCTAssertEqual(loaded.first?.query, "问题 25")
        XCTAssertEqual(loaded.last?.query, "问题 6")

        TutorHistoryStore.clear(defaults: defaults)
        XCTAssertTrue(TutorHistoryStore.load(defaults: defaults).isEmpty)
    }
}
