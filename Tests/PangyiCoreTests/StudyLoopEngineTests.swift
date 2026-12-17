import XCTest
@testable import PangyiCore

final class StudyLoopEngineTests: XCTestCase {
    func testWordPoolMergesFavoritesAndWordBooksWithoutDuplicates() {
        let fav = StudyItem(kind: .word, russianText: "книга", stressedText: "кни\u{0301}га", chineseMeaning: "书")
        let entry1 = WordEntry(id: "w1", lemma: "книга", stressed: "кни\u{0301}га", posZh: "名词", posRu: "сущ.", meaningZh: "书", exampleRu: "Это книга.", exampleZh: "这是书。")
        let entry2 = WordEntry(id: "w2", lemma: "вода", stressed: "вода\u{0301}", posZh: "名词", posRu: "сущ.", meaningZh: "水", exampleRu: "Вода.", exampleZh: "水。")
        let book = WordBook(id: "b1", titleZh: "A1", titleRu: "A1", level: "A1", words: [entry1, entry2])

        let pool = StudyLoopEngine.buildWordPool(books: [book], favorites: [fav])
        XCTAssertEqual(pool.count, 2)
        XCTAssertEqual(pool.first?.sourceTag, "收藏")
    }

    func testSpellingMatchNormalizesAccentsAndYo() {
        XCTAssertTrue(StudyLoopEngine.isSpellingMatch(input: "елка", target: "ёлка", lenientYo: true))
        XCTAssertFalse(StudyLoopEngine.isSpellingMatch(input: "елка", target: "ёлка", lenientYo: false))
        XCTAssertTrue(StudyLoopEngine.isSpellingMatch(input: "книга", target: "кни\u{0301}га"))
    }

    func testSpellingProgressStoreRemembersLastBookAndIsolatesAnsweredWords() {
        let suiteName = "pangyi.spelling.prog.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        _ = SpellingProgressStore.recordAnswered(bookID: "book-a1", wordID: "w1", defaults: defaults)
        _ = SpellingProgressStore.recordAnswered(bookID: "book-a1", wordID: "w2", defaults: defaults)
        XCTAssertEqual(SpellingProgressStore.load(defaults: defaults).lastBookID, "book-a1")
        XCTAssertEqual(
            SpellingProgressStore.nextUnansweredIndex(in: ["w1", "w2", "w3"], bookID: "book-a1", defaults: defaults),
            2
        )
        // Switching to another book does not collide
        XCTAssertEqual(
            SpellingProgressStore.nextUnansweredIndex(in: ["w1", "w2", "w3"], bookID: "book-a2", defaults: defaults),
            0
        )
    }

func testVocabDrillsProgressStoreAndWordGamesBestStore() {
        let suiteName = "pangyi.test.drills.games.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        VocabDrillsProgressStore.saveMode("listening", defaults: defaults)
        _ = VocabDrillsProgressStore.recordWrong(wordID: "w1", defaults: defaults)
        _ = VocabDrillsProgressStore.recordWrong(wordID: "w2", defaults: defaults)
        XCTAssertEqual(VocabDrillsProgressStore.load(defaults: defaults).lastModeRaw, "listening")
        XCTAssertEqual(VocabDrillsProgressStore.load(defaults: defaults).wrongWordIDs, ["w1", "w2"])

        _ = VocabDrillsProgressStore.removeWrong(wordID: "w1", defaults: defaults)
        XCTAssertEqual(VocabDrillsProgressStore.load(defaults: defaults).wrongWordIDs, ["w2"])

        _ = WordGamesBestStore.recordScramble(seconds: 12, defaults: defaults)
        _ = WordGamesBestStore.recordScramble(seconds: 7, defaults: defaults)
        _ = WordGamesBestStore.recordScramble(seconds: 15, defaults: defaults)
        _ = WordGamesBestStore.recordTimed(score: 40, defaults: defaults)
        _ = WordGamesBestStore.recordTimed(score: 20, defaults: defaults)
        _ = WordGamesBestStore.recordSpotError(score: 30, defaults: defaults)
        let best = WordGamesBestStore.load(defaults: defaults)
        XCTAssertEqual(best.bestScrambleSeconds, 7)
        XCTAssertEqual(best.bestTimedScore, 40)
        XCTAssertEqual(best.bestSpotErrorScore, 30)
    }

func testVocabPairingRoundAndPairingModePersistence() {
        let suiteName = "pangyi.test.pairing.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let pool = [
            StudyPoolWord(id: "w1", russian: "дом", stressed: "дом", meaningZh: "房子", sourceTag: "A1"),
            StudyPoolWord(id: "w2", russian: "книга", stressed: "кни́га", meaningZh: "书", sourceTag: "A1"),
            StudyPoolWord(id: "w3", russian: "вода", stressed: "вода́", meaningZh: "水", sourceTag: "A1"),
            StudyPoolWord(id: "w4", russian: "чай", stressed: "чай", meaningZh: "茶", sourceTag: "A1")
        ]
        let round = StudyLoopEngine.buildPairingRound(from: pool, offset: 0, count: 4)
        XCTAssertEqual(round.leftItems.count, 4)
        XCTAssertEqual(round.rightItems.count, 4)
        XCTAssertEqual(Set(round.leftItems.map(\.id)), Set(round.rightItems.map(\.id)))
        XCTAssertNotEqual(round.leftItems.map(\.id), round.rightItems.map(\.id))

        VocabDrillsProgressStore.saveMode("pairing", defaults: defaults)
        _ = VocabDrillsProgressStore.recordWrong(wordID: "w2", defaults: defaults)
        XCTAssertEqual(VocabDrillsProgressStore.load(defaults: defaults).lastModeRaw, "pairing")
        XCTAssertEqual(VocabDrillsProgressStore.load(defaults: defaults).wrongWordIDs, ["w2"])
    }

    func testLearnerProfilePersistenceAndRecommendations() {
        let suiteName = "pangyi.test.profile.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let initial = LearnerProfileStore.load(defaults: defaults)
        XCTAssertFalse(initial.isOnboarded)
        XCTAssertEqual(initial.dailyMinutes, 15)

        let saved = LearnerProfile(level: .elementary, goal: .exam, dailyMinutes: 250, isOnboarded: true)
        XCTAssertEqual(saved.dailyMinutes, 120)
        LearnerProfileStore.save(saved, defaults: defaults)

        let loaded = LearnerProfileStore.load(defaults: defaults)
        XCTAssertEqual(loaded, saved)
        XCTAssertEqual(loaded.recommendedFeatureIDs(), ["wordbooks", "forms", "mock"])

        LearnerProfileStore.reset(defaults: defaults)
        XCTAssertFalse(LearnerProfileStore.load(defaults: defaults).isOnboarded)
    }

    func testStudyClosingSummaryPrioritizesDueThenMistakesThenWordbooksThenCheckIn() {
        let s1 = StudyLoopEngine.buildClosingSummary(dueCount: 3, mistakeCount: 2, masteredCount: 5, dailyGoalCount: 15, totalSavedCount: 10)
        XCTAssertEqual(s1.nextFeatureID, "review")

        let s2 = StudyLoopEngine.buildClosingSummary(dueCount: 0, mistakeCount: 2, masteredCount: 5, dailyGoalCount: 15, totalSavedCount: 10)
        XCTAssertEqual(s2.nextFeatureID, "mistakes")

        let s3 = StudyLoopEngine.buildClosingSummary(dueCount: 0, mistakeCount: 0, masteredCount: 0, dailyGoalCount: 15, totalSavedCount: 0)
        XCTAssertEqual(s3.nextFeatureID, "wordbooks")

        let s4 = StudyLoopEngine.buildClosingSummary(dueCount: 0, mistakeCount: 0, masteredCount: 8, dailyGoalCount: 15, totalSavedCount: 10)
        XCTAssertEqual(s4.nextFeatureID, "checkIn")
    }
}
