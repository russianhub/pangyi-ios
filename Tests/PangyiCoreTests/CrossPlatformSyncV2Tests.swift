import XCTest
@testable import PangyiCore

final class CrossPlatformSyncV2Tests: XCTestCase {
    func testMergeSnapshotsCombinesAll8DomainsAndRespectsTombstones() {
        let local = PangyiUnifiedSyncV2(
            schemaVersion: 2,
            platform: "ios",
            generatedAtISO: "2026-12-19T10:00:00Z",
            profile: SyncProfileV2(displayName: "iOSName", updatedAtISO: "2026-12-19T09:00:00Z"),
            savedWords: [
                SyncVocabEntryV2(id: "w1", lemma: "мир", stress: "ми́р", gloss: "世界", stage: 1, nextReviewEpochDay: 20500, correctCount: 2, wrongCount: 0, updatedAtISO: "2026-12-19T08:00:00Z"),
                SyncVocabEntryV2(id: "w2", lemma: "книга", stress: "кни́га", gloss: "书", stage: 2, nextReviewEpochDay: 20502, correctCount: 4, wrongCount: 1, updatedAtISO: "2026-12-19T08:00:00Z")
            ],
            favoriteSentences: [
                SyncSentenceEntryV2(id: "s1", russianText: "Привет, мир!", chineseMeaning: "你好世界", updatedAtISO: "2026-12-19T08:00:00Z")
            ],
            wordbookProgress: [
                "cet4": SyncWordbookProgressV2(bookId: "cet4", learnedIds: ["1", "2"], masteredIds: ["1"], lastIndex: 2, updatedAtISO: "2026-12-19T08:00:00Z")
            ],
            examWrongIds: ["q1", "q2"],
            examScores: [SyncExamScoreV2(examId: "trki1", score: 85, total: 100, completedAtISO: "2026-12-18T12:00:00Z")],
            readingProgress: ["art1": SyncReadingProgressV2(articleId: "art1", percent: 40, completed: false, updatedAtISO: "2026-12-19T08:00:00Z")],
            readingNotes: [SyncReadingNoteV2(id: "n1", articleId: "art1", quote: "дом", note: "old", updatedAtISO: "2026-12-19T08:00:00Z")],
            studyHeatmap: ["20499": 3],
            checkInDates: ["2026-12-18"],
            focusDailySeconds: ["2026-12-18": 900],
            focusTotalSeconds: 900,
            unlockedAchievements: ["first_word"],
            recentSearches: ["мир"],
            goals: SyncGoalsV2(dailyReviewGoal: 15, ebbinghausIntensity: "STANDARD", leaderboardScore: 100, updatedAtISO: "2026-12-19T08:00:00Z"),
            tombstones: SyncTombstonesV2()
        )

        let remote = PangyiUnifiedSyncV2(
            schemaVersion: 2,
            platform: "android",
            generatedAtISO: "2026-12-19T12:00:00Z",
            profile: SyncProfileV2(displayName: "AndroidUpdated", updatedAtISO: "2026-12-19T11:00:00Z"),
            savedWords: [
                SyncVocabEntryV2(id: "w1", lemma: "мир", stress: "ми́р", gloss: "世界", stage: 3, nextReviewEpochDay: 20510, correctCount: 6, wrongCount: 0, updatedAtISO: "2026-12-19T11:00:00Z"),
                SyncVocabEntryV2(id: "w3", lemma: "друг", stress: "дру́г", gloss: "朋友", stage: 1, nextReviewEpochDay: 20501, correctCount: 1, wrongCount: 0, updatedAtISO: "2026-12-19T11:00:00Z")
            ],
            favoriteSentences: [],
            wordbookProgress: [
                "cet4": SyncWordbookProgressV2(bookId: "cet4", learnedIds: ["2", "3"], masteredIds: ["2"], lastIndex: 5, updatedAtISO: "2026-12-19T11:00:00Z")
            ],
            examWrongIds: ["q3"],
            examScores: [SyncExamScoreV2(examId: "trki1", score: 92, total: 100, completedAtISO: "2026-12-19T11:00:00Z")],
            readingProgress: ["art1": SyncReadingProgressV2(articleId: "art1", percent: 100, completed: true, updatedAtISO: "2026-12-19T11:00:00Z")],
            readingNotes: [SyncReadingNoteV2(id: "n1", articleId: "art1", quote: "дом", note: "updated", updatedAtISO: "2026-12-19T11:00:00Z")],
            studyHeatmap: ["20499": 7, "20500": 2],
            checkInDates: ["2026-12-19"],
            focusDailySeconds: ["2026-12-19": 1200],
            focusTotalSeconds: 2100,
            unlockedAchievements: ["streak_7"],
            recentSearches: ["друг"],
            goals: SyncGoalsV2(dailyReviewGoal: 25, ebbinghausIntensity: "INTENSIVE", leaderboardScore: 220, updatedAtISO: "2026-12-19T11:00:00Z"),
            tombstones: SyncTombstonesV2(
                vocab: [SyncTombstoneEntry(id: "книга", deletedAtISO: "2026-12-19T10:30:00Z")],
                examWrong: [SyncTombstoneEntry(id: "q2", deletedAtISO: "2026-12-19T10:30:00Z")]
            )
        )

        let merged = CrossPlatformSyncV2Engine.mergeSnapshots(local: local, remote: remote)

        XCTAssertEqual(merged.profile.displayName, "AndroidUpdated")
        XCTAssertEqual(merged.savedWords.map(\.lemma).sorted(), ["друг", "мир"])
        let mir = merged.savedWords.first(where: { $0.lemma == "мир" })
        XCTAssertEqual(mir?.stage, 3)
        XCTAssertEqual(mir?.nextReviewEpochDay, 20510)
        XCTAssertEqual(merged.wordbookProgress["cet4"]?.learnedIds, ["1", "2", "3"])
        XCTAssertEqual(merged.wordbookProgress["cet4"]?.lastIndex, 5)
        XCTAssertEqual(merged.examWrongIds, ["q1", "q3"])
        XCTAssertEqual(merged.examScores.count, 2)
        XCTAssertEqual(merged.readingProgress["art1"]?.completed, true)
        XCTAssertEqual(merged.readingNotes.first?.note, "updated")
        XCTAssertEqual(merged.studyHeatmap["20499"], 7)
        XCTAssertEqual(merged.checkInDates, ["2026-12-18", "2026-12-19"])
        XCTAssertEqual(merged.focusTotalSeconds, 2100)
        XCTAssertEqual(merged.unlockedAchievements, ["first_word", "streak_7"])
        XCTAssertEqual(merged.goals.dailyReviewGoal, 25)
        XCTAssertEqual(merged.goals.leaderboardScore, 220)
    }

    func testSyncAuthorizationDefaultsToFalse() {
        let suite = UserDefaults(suiteName: "pangyi.test.syncv2.\(UUID().uuidString)")!
        XCTAssertFalse(CrossPlatformSyncAuthStore.isAuthorized(defaults: suite))
        CrossPlatformSyncAuthStore.setAuthorized(true, defaults: suite)
        XCTAssertTrue(CrossPlatformSyncAuthStore.isAuthorized(defaults: suite))
    }

    func testWordbookProgressBidirectionalExportAndApply() {
        let suite = UserDefaults(suiteName: "pangyi.test.syncv2.wb.\(UUID().uuidString)")!
        var wb = WordBooksMemoryState()
        wb.addBook("cet4")
        wb.markWordKnown(bookID: "cet4", wordID: "w_1")
        wb.markWordAgain(bookID: "cet4", wordID: "w_2")
        wb.save(to: suite)

        let store = StudyRepository(persistence: InMemoryStudyPersistence())
        let exported = CrossPlatformSyncV2Engine.exportCurrent(store: store, defaults: suite)
        XCTAssertEqual(exported.wordbookProgress["cet4"]?.masteredIds, ["w_1"])
        XCTAssertEqual(exported.wordbookProgress["cet4"]?.learnedIds, ["w_1", "w_2"])

        let remoteSnap = PangyiUnifiedSyncV2(
            schemaVersion: 2,
            platform: "android",
            generatedAtISO: "2026-12-20T08:00:00Z",
            wordbookProgress: [
                "cet4": SyncWordbookProgressV2(bookId: "cet4", learnedIds: ["w_2", "w_3"], masteredIds: ["w_2"], lastIndex: 3, updatedAtISO: "2026-12-20T08:00:00Z")
            ]
        )
        let raw = CrossPlatformSyncV2Engine.encodeJSON(remoteSnap)
        let outcome = CrossPlatformSyncV2Engine.applyRemoteJSON(raw, into: store, defaults: suite)
        XCTAssertNotNil(outcome)

        let reloaded = WordBooksMemoryState.load(from: suite)
        XCTAssertEqual(reloaded.progress(for: "cet4").masteredWordIDs, Set(["w_1", "w_2"]))
        XCTAssertTrue(reloaded.progress(for: "cet4").reviewWordIDs.contains("w_3"))
    }

    func testApplyRemoteJSONUpdatesExistingWordSRSProgressAndExportsRealGoals() {
        let suiteName = "pangyi.test.syncv2.srs.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        defer { suite.removePersistentDomain(forName: suiteName) }

        AppPreferencesStore.save(
            AppPreferences(ebbinghausIntensity: .sprint, dailyReviewGoal: 30),
            defaults: suite
        )

        let store = StudyRepository(persistence: InMemoryStudyPersistence())
        let initialDue = Date(timeIntervalSince1970: 20_500 * 86_400.0)
        store.upsertFavorite(
            StudyItem(
                id: "word:привет",
                kind: .word,
                russianText: "привет",
                stressedText: "приве́т",
                lemma: "привет",
                chineseMeaning: "你好",
                reviewState: ReviewState(dueAt: initialDue, streak: 1)
            )
        )

        let exported = CrossPlatformSyncV2Engine.exportCurrent(store: store, defaults: suite)
        XCTAssertEqual(exported.goals.dailyReviewGoal, 30)
        XCTAssertEqual(exported.goals.ebbinghausIntensity, "SPRINT")

        let remoteSnap = PangyiUnifiedSyncV2(
            schemaVersion: 2,
            platform: "android",
            generatedAtISO: "2099-01-01T00:00:00Z",
            savedWords: [
                SyncVocabEntryV2(
                    id: "android_privet",
                    lemma: "привет",
                    stress: "приве́т",
                    gloss: "你好",
                    stage: 5,
                    nextReviewEpochDay: 20_520,
                    correctCount: 5,
                    wrongCount: 0,
                    updatedAtISO: "2099-01-01T00:00:00Z"
                )
            ],
            goals: SyncGoalsV2(
                dailyReviewGoal: 40,
                ebbinghausIntensity: "GENTLE",
                leaderboardScore: 300,
                updatedAtISO: "2099-01-01T00:00:00Z"
            )
        )
        let raw = CrossPlatformSyncV2Engine.encodeJSON(remoteSnap)
        let outcome = CrossPlatformSyncV2Engine.applyRemoteJSON(raw, into: store, defaults: suite)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.addedItemsCount, 0)

        let updated = store.allItems().first(where: { $0.lemma == "привет" })
        XCTAssertEqual(updated?.reviewState.streak, 5)
        XCTAssertEqual(
            Int64(floor((updated?.reviewState.dueAt.timeIntervalSince1970 ?? 0) / 86_400.0)),
            20_520
        )

        let syncedPrefs = AppPreferencesStore.load(defaults: suite)
        XCTAssertEqual(syncedPrefs.dailyReviewGoal, 40)
        XCTAssertEqual(syncedPrefs.ebbinghausIntensity, .gentle)
    }

    func testResetAccountStateClearsTombstonesAndMapsAndroidRelaxedWithStageBounds() {
        let suiteName = "pangyi.test.syncv2.wave15.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        defer { suite.removePersistentDomain(forName: suiteName) }

        CrossPlatformSyncAuthStore.setAuthorized(true, defaults: suite)
        CrossPlatformSyncAuthStore.setRevision(7, defaults: suite)
        CrossPlatformSyncAuthStore.setLastSyncedUserId("user_a", defaults: suite)
        CrossPlatformSyncAuthStore.recordVocabTombstone(id: "книга", nowISO: "2099-01-01T00:00:00Z", defaults: suite)
        XCTAssertEqual(CrossPlatformSyncAuthStore.loadTombstones(defaults: suite).vocab.count, 1)

        // Switching/logging out must wipe tombstones so User A's deletions never delete User B's words
        CrossPlatformSyncAuthStore.resetAccountState(defaults: suite)
        XCTAssertFalse(CrossPlatformSyncAuthStore.isAuthorized(defaults: suite))
        XCTAssertEqual(CrossPlatformSyncAuthStore.revision(defaults: suite), 0)
        XCTAssertEqual(CrossPlatformSyncAuthStore.lastSyncedUserId(defaults: suite), "")
        XCTAssertTrue(CrossPlatformSyncAuthStore.loadTombstones(defaults: suite).vocab.isEmpty)

        let store = StudyRepository(persistence: InMemoryStudyPersistence())
        let remoteSnap = PangyiUnifiedSyncV2(
            schemaVersion: 2,
            platform: "android",
            generatedAtISO: "2099-02-01T00:00:00Z",
            savedWords: [
                SyncVocabEntryV2(id: "w_book", lemma: "книга", stress: "кни́га", gloss: "书", stage: 99, nextReviewEpochDay: -5, correctCount: -3, wrongCount: -1, updatedAtISO: "2026-12-01T00:00:00Z"),
                SyncVocabEntryV2(id: "w_neg", lemma: "дом", stress: "до́м", gloss: "家", stage: -4, nextReviewEpochDay: 20_500, correctCount: 1, wrongCount: 0, updatedAtISO: "2026-12-01T00:00:00Z")
            ],
            goals: SyncGoalsV2(
                dailyReviewGoal: 20,
                ebbinghausIntensity: "RELAXED",
                leaderboardScore: 50,
                updatedAtISO: "2099-02-01T00:00:00Z"
            )
        )
        let raw = CrossPlatformSyncV2Engine.encodeJSON(remoteSnap)
        let outcome = CrossPlatformSyncV2Engine.applyRemoteJSON(raw, into: store, defaults: suite)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.addedItemsCount, 2)
        let mergedBook = outcome?.mergedSnapshot.savedWords.first(where: { $0.lemma == "книга" })
        let mergedDom = outcome?.mergedSnapshot.savedWords.first(where: { $0.lemma == "дом" })
        XCTAssertEqual(mergedBook?.stage, 7)
        XCTAssertEqual(mergedBook?.nextReviewEpochDay, 0)
        XCTAssertEqual(mergedBook?.correctCount, 0)
        XCTAssertEqual(mergedDom?.stage, 0)
        XCTAssertEqual(AppPreferencesStore.load(defaults: suite).ebbinghausIntensity, .gentle)
    }
}
