import XCTest
@testable import PangyiCore

final class MediaDocumentToolsTests: XCTestCase {
    func testTranslationAlternativesAppliesExplainableLocalRules() {
        let zh = TranslationAlternativesEngine.generate(
            source: "Принесите чай",
            literal: "请给我一杯热茶",
            target: .chinese
        )
        XCTAssertEqual(zh.literal, "请给我一杯热茶")
        XCTAssertTrue(zh.idiomatic.contains("麻烦帮我拿一下"))
        XCTAssertFalse(zh.appliedRulesZh.isEmpty)

        let ru = TranslationAlternativesEngine.generate(
            source: "你好",
            literal: "Привет, я хочу кофе",
            target: .russian
        )
        XCTAssertTrue(ru.idiomatic.contains("Здравствуйте"))
    }

    func testDocumentChunkerSplitsLongTextWithinLimit() {
        let text = String(repeating: "А", count: 450)
        let chunks = DocumentTextChunker.splitForConfirmation(text, maxScalars: 200)
        XCTAssertEqual(chunks.count, 3)
        XCTAssertTrue(chunks.allSatisfy { $0.unicodeScalars.count <= 200 })
    }

    func testMediaDurationPolicyEnforces60SecondLimit() {
        XCTAssertTrue(MediaDurationPolicy.isAllowed(durationSeconds: 30))
        XCTAssertTrue(MediaDurationPolicy.isAllowed(durationSeconds: 60))
        XCTAssertFalse(MediaDurationPolicy.isAllowed(durationSeconds: 61))
        XCTAssertFalse(MediaDurationPolicy.isAllowed(durationSeconds: 0))
    }

    func testOCRCleanupAndSentenceSplitting() {
        let raw = "Привет, друг!\nКак дела?\n\nСегодня тепло."
        let cleaned = DocumentTextChunker.cleanupOCRText(raw)
        XCTAssertEqual(cleaned, "Привет, друг! Как дела?\n\nСегодня тепло.")

        let sentences = DocumentTextChunker.splitSentences(raw)
        XCTAssertEqual(sentences.count, 3)
        XCTAssertEqual(sentences[0], "Привет, друг!")
    }
}
