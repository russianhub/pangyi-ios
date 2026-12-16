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

    func testDialectWordComparisonsHasFourteenDistinctWords() {
        let list = RussianToolsEngine.dialectWordComparisons
        XCTAssertEqual(list.count, 14)
        XCTAssertEqual(Set(list.map(\.id)).count, 14)
        for item in list {
            XCTAssertFalse(item.wordRu.isEmpty)
            XCTAssertFalse(item.standardReadZh.isEmpty)
            XCTAssertFalse(item.regionalReadZh.isEmpty)
        }
    }

    func testPhonicsListeningPairsAndTypingShortSentencesBestCPM() {
        let pairs = RussianToolsEngine.phonicsListeningPairs
        XCTAssertGreaterThanOrEqual(pairs.count, 4)
        let joined = pairs.map { "\($0.left)/\($0.right)" }.joined(separator: ",")
        for required in ["ба/па", "жа/ша", "за/са", "ма/мя"] {
            XCTAssertTrue(joined.contains(required), "Missing required phonics contrast \(required)")
        }
        XCTAssertGreaterThanOrEqual(RussianToolsEngine.typingShortSentences.count, 4)
        XCTAssertEqual(RussianToolsEngine.computeCharactersPerMinute(charCount: 30, elapsedSeconds: 30), 60)

        let suiteName = "pangyi.typing.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        XCTAssertEqual(RussianToolsEngine.loadBestTypingCPM(defaults: defaults), 0)
        XCTAssertEqual(RussianToolsEngine.updateBestTypingCPM(84, defaults: defaults), 84)
        XCTAssertEqual(RussianToolsEngine.updateBestTypingCPM(72, defaults: defaults), 84)
        defaults.set(NSNumber(value: 96), forKey: RussianToolsEngine.bestTypingCPMKey)
        XCTAssertEqual(RussianToolsEngine.loadBestTypingCPM(defaults: defaults), 96)
    }

    func testCompoundAndGivenNameExamplesHasEightOriginalEntries() {
        let examples = RussianToolsEngine.compoundAndGivenNameExamples
        XCTAssertEqual(examples.count, 8)
        XCTAssertEqual(Set(examples.map(\.id)).count, 8)
        for ex in examples {
            XCTAssertFalse(ex.chinese.isEmpty)
            XCTAssertFalse(ex.russian.isEmpty)
            XCTAssertFalse(ex.noteZh.isEmpty)
        }
    }

func testTypingRecentSpeedsStoreCapsAtTenNewestFirstAndDistinctKeys() {
        let suiteName = "pangyi.test.typing.recent10.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertNotEqual(TypingRecentSpeedsStore.storageKey, PronunciationRecentScoresStore.storageKey)
        XCTAssertNotEqual(TypingRecentSpeedsStore.storageKey, MixedSpeechSpeedStore.storageKey)

        for cpm in 10...22 {
            _ = TypingRecentSpeedsStore.record(cpm: cpm, defaults: defaults)
        }
        let loaded = TypingRecentSpeedsStore.load(defaults: defaults)
        XCTAssertEqual(loaded.count, 10)
        XCTAssertEqual(loaded.first?.cpm, 22)
        XCTAssertEqual(loaded.last?.cpm, 13)
    }

func testSoftSignQuizBuilderReturnsSixValidQuestions() {
        let suiteName = "pangyi.test.tools.softsign.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let questions = SoftSignQuizBuilder.buildQuestions(limit: 6)
        XCTAssertEqual(questions.count, 6)
        for q in questions {
            XCTAssertEqual(q.options.count, 2)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
        }
        _ = SoftSignWrongStore.recordWrong(questionID: questions[0].id, defaults: defaults)
        XCTAssertEqual(SoftSignWrongStore.load(defaults: defaults), [questions[0].id])
    }
}
