import XCTest
@testable import PangyiCore

final class SpeakingCourseTests: XCTestCase {
    func testPronunciationScorerGivesProportionalScoreAndNeverHardcodesFullScore() {
        let target = "Принеси\u{0301}те, пожа\u{0301}луйста, тёплый я\u{0301}годный морс."

        let exact = PronunciationScorer.evaluate(
            recognized: "принесите пожалуйста теплый ягодный морс",
            target: target
        )
        XCTAssertEqual(exact.score, 100)
        XCTAssertTrue(exact.missedWords.isEmpty)
        XCTAssertTrue(exact.extraWords.isEmpty)

        let partial = PronunciationScorer.evaluate(
            recognized: "принесите морс",
            target: target
        )
        XCTAssertGreaterThan(partial.score, 0)
        XCTAssertLessThan(partial.score, 100)
        XCTAssertEqual(partial.matchedWords.count, 2)
        XCTAssertEqual(partial.missedWords.count, 3)

        let wrong = PronunciationScorer.evaluate(
            recognized: "автобус метро школа",
            target: target
        )
        XCTAssertEqual(wrong.score, 0)
        XCTAssertTrue(wrong.matchedWords.isEmpty)

        let empty = PronunciationScorer.evaluate(recognized: "", target: target)
        XCTAssertEqual(empty.score, 0)
    }

    func testPronunciationScorerPreventsRepeatedWordGaming() {
        let target = "Где здесь примерочная?"
        let repeated = PronunciationScorer.evaluate(recognized: "где где где", target: target)
        XCTAssertLessThan(repeated.score, 60)
        XCTAssertEqual(repeated.matchedWords, ["где"])
        XCTAssertEqual(repeated.missedWords.count, 2)
    }

    func testSpeakingCourseValidatorRejectsInvalidOptionCounts() {
        let badTurn = SpeakingTurn(
            id: "t1",
            partnerRoleZh: "服务员",
            partnerRoleRu: "Официант",
            partnerRu: "Добрый вечер!",
            partnerStressedRu: "До\u{0301}брый ве\u{0301}чер!",
            partnerZh: "晚上好！",
            options: [
                SpeakingOption(id: "o1", ruText: "A", stressedRu: "А", zhText: "甲", isCorrect: true, explanationZh: "e", explanationRu: "e"),
                SpeakingOption(id: "o2", ruText: "B", stressedRu: "Б", zhText: "乙", isCorrect: true, explanationZh: "e", explanationRu: "e"),
                SpeakingOption(id: "o3", ruText: "C", stressedRu: "В", zhText: "丙", isCorrect: false, explanationZh: "e", explanationRu: "e")
            ]
        )
        let scenario = SpeakingScenario(
            id: "s1", category: "restaurant", level: "A1",
            titleZh: "餐厅", titleRu: "Ресторан", summaryZh: "s", summaryRu: "s",
            turns: Array(repeating: badTurn, count: 6)
        )
        let course = SpeakingCourse(version: 1, language: "ru", scenarios: [scenario, scenario, scenario, scenario])
        XCTAssertFalse(SpeakingCourse.isValid(course))
    }

    func testRehearsalSubtitleEntryMapsLanguagesCorrectly() {
        let ruToZh = RehearsalSubtitleEntry(
            sourceText: "Где здесь метро?",
            translatedText: "地铁在哪里？",
            sourceLanguage: .russian
        )
        XCTAssertEqual(ruToZh.russianText, "Где здесь метро?")
        XCTAssertEqual(ruToZh.chineseText, "地铁在哪里？")

        let zhToRu = RehearsalSubtitleEntry(
            sourceText: "谢谢你的帮助",
            translatedText: "Спасибо за помощь",
            sourceLanguage: .chinese
        )
        XCTAssertEqual(zhToRu.russianText, "Спасибо за помощь")
        XCTAssertEqual(zhToRu.chineseText, "谢谢你的帮助")
    }

    func testPronunciationRecentScoresStoreKeepsMaxTenNewestFirst() {
        let suiteName = "pangyi.pron.recent.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        for i in 1...12 {
            _ = PronunciationRecentScoresStore.record(
                phraseID: "p-\(i)",
                phraseText: "Слово \(i)",
                score: 50 + i,
                defaults: defaults
            )
        }
        let loaded = PronunciationRecentScoresStore.load(defaults: defaults)
        XCTAssertEqual(loaded.count, 10)
        XCTAssertEqual(loaded.first?.phraseText, "Слово 12")
        XCTAssertEqual(loaded.first?.score, 62)
        XCTAssertEqual(loaded.last?.phraseText, "Слово 3")
    }

    func testSimultaneousHistoryStoreKeepsMaxFifteenAndClears() {
        let suiteName = "pangyi.sim.hist.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        for i in 1...18 {
            let entry = RehearsalSubtitleEntry(
                sourceText: "Фраза \(i)",
                translatedText: "句子 \(i)",
                sourceLanguage: .russian
            )
            _ = SimultaneousHistoryStore.record(entry, defaults: defaults)
        }
        let loaded = SimultaneousHistoryStore.load(defaults: defaults)
        XCTAssertEqual(loaded.count, 15)
        XCTAssertEqual(loaded.first?.russianText, "Фраза 18")
        XCTAssertEqual(loaded.last?.russianText, "Фраза 4")

        SimultaneousHistoryStore.clear(defaults: defaults)
        XCTAssertTrue(SimultaneousHistoryStore.load(defaults: defaults).isEmpty)
    }
}
