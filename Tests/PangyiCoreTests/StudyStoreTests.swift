import XCTest
@testable import PangyiCore

final class StudyStoreTests: XCTestCase {
    func testToggleFavoriteWordWithContextAndDeduplication() {
        let store = StudyRepository(persistence: InMemoryStudyPersistence())
        let now = Date(timeIntervalSince1970: 1_000)
        let word = StudyItem(
            kind: .word,
            russianText: "врачу",
            stressedText: "врачу́",
            lemma: "врач",
            chineseMeaning: "医生，医师",
            contextSentence: "Мне нужно записаться к врачу.",
            createdAt: now
        )

        XCTAssertTrue(store.toggleFavorite(word))
        XCTAssertTrue(store.contains(id: word.id))
        XCTAssertEqual(store.allItems().first?.contextSentence, "Мне нужно записаться к врачу.")

        // 带重音符号的同一词应生成相同去重 ID
        let accentedDuplicate = StudyItem(
            kind: .word,
            russianText: "врачу\u{0301}",
            chineseMeaning: "医生",
            createdAt: now
        )
        XCTAssertEqual(word.id, accentedDuplicate.id)
        XCTAssertFalse(store.toggleFavorite(accentedDuplicate))
        XCTAssertTrue(store.allItems().isEmpty)
    }

    func testDueReviewScheduleAndClearAll() {
        let store = StudyRepository(persistence: InMemoryStudyPersistence())
        let day0 = Date(timeIntervalSince1970: 0)
        let sentence = StudyItem(
            kind: .sentence,
            russianText: "Мне нужно записаться к врачу.",
            chineseMeaning: "我需要预约看医生。",
            createdAt: day0
        )

        store.upsertFavorite(sentence)
        XCTAssertEqual(store.dueItems(at: day0).count, 1)

        store.recordReview(id: sentence.id, remembered: true, at: day0)
        XCTAssertEqual(store.dueItems(at: day0.addingTimeInterval(3_600)).count, 0)
        XCTAssertEqual(store.dueItems(at: day0.addingTimeInterval(86_400)).count, 1)

        store.clearAllFavorites()
        XCTAssertTrue(store.allItems().isEmpty)
    }

    func testSessionHistoryStaysInMemoryOnly() {
        let persistence = InMemoryStudyPersistence()
        let store = StudyRepository(persistence: persistence)
        store.appendSessionHistory(
            SessionHistoryEntry(
                sourceText: "Привет",
                translatedText: "你好",
                sourceLanguage: .russian
            )
        )
        XCTAssertEqual(store.recentSessionHistory().count, 1)
        // 确认未写入持久化存储
        XCTAssertTrue(persistence.loadItems().isEmpty)

        store.clearSessionHistory()
        XCTAssertTrue(store.recentSessionHistory().isEmpty)
    }

    func testLookupHistoryCapsAtFortyNewestFirstAndClears() {
        let suiteName = "pangyi.lookup.history.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        for i in 1...45 {
            LookupHistoryStore.record(lemma: "слово\(i)", chineseMeaning: "词\(i)", defaults: defaults)
        }
        let loaded = LookupHistoryStore.load(defaults: defaults)
        XCTAssertEqual(loaded.count, 40)
        XCTAssertEqual(loaded.first?.lemma, "слово45")

        LookupHistoryStore.clear(defaults: defaults)
        XCTAssertTrue(LookupHistoryStore.load(defaults: defaults).isEmpty)
    }

    func testStudyItemPreservesSourceArticleMetadata() {
        let lexeme = Lexeme(id: "lx-1", lemma: "чай", stress: "чай", gloss: "茶", forms: nil, examples: nil, source: nil)
        let item = StudyItem.fromLexeme(lexeme, sourceArticleID: "a1-morning-tea", sourceArticleTitle: "清晨喝茶")
        XCTAssertEqual(item.sourceArticleID, "a1-morning-tea")
        XCTAssertEqual(item.sourceArticleTitle, "清晨喝茶")
    }
}
