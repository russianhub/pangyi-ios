import XCTest
@testable import PangyiCore

final class LocalCommunityTests: XCTestCase {
    func testLocalBackupAndRankingAreDeviceOnly() {
        let items = [StudyItem(id: "w1", kind: .word, russianText: "мир", chineseMeaning: "世界")]
        let snap = LocalBackupSummary.make(items: items, checkInDates: ["2026-12-15"])
        XCTAssertTrue(snap.deviceOnly)
        XCTAssertEqual(snap.savedItemsCount, 1)
        XCTAssertEqual(snap.checkInDaysCount, 1)

        let ranking = LocalCommunityEngine.buildLocalRanking(items: items, checkInDates: ["2026-12-15"])
        XCTAssertEqual(ranking.count, 4)
        XCTAssertEqual(ranking.filter(\.isCurrentUser).count, 1)
    }

    func testLocalBackupBundleRoundTripAndCheckInMerge() throws {
        let items = [StudyItem(id: "w1", kind: .word, russianText: "книга", chineseMeaning: "书")]
        let teams = [LocalTeamGoal(id: "t1", name: "测试组", targetWords: 30, noteZh: "本地")]
        let bundle = LocalBackupBundle.make(items: items, checkInDates: ["2026-12-14", "2026-12-15"], teams: teams)
        let data = Data(bundle.encodedJSON().utf8)
        let decoded = try LocalBackupBundle.decode(from: data)
        XCTAssertEqual(decoded.items.count, 1)
        XCTAssertEqual(decoded.checkInDates, ["2026-12-14", "2026-12-15"])
        XCTAssertEqual(decoded.teams.count, 1)
    }

    func testLocalBackupBundleSchemaVersionAndUnknownFieldTolerance() throws {
        let bundle = LocalBackupBundle.make(items: [], checkInDates: ["2026-12-15"], teams: [])
        XCTAssertEqual(bundle.schemaVersion, LocalBackupBundle.currentSchemaVersion)

        let incomingJSON = """
        {
          "version": 1,
          "schemaVersion": 2,
          "exportedAt": "2026-12-15T00:00:00Z",
          "deviceOnly": true,
          "unknownFutureField": "should-be-ignored",
          "items": [],
          "checkInDates": ["2026-12-12", "2026-12-14"],
          "teams": []
        }
        """
        let decoded = try LocalBackupBundle.decode(from: Data(incomingJSON.utf8))
        XCTAssertEqual(decoded.schemaVersion, 2)
        XCTAssertNil(decoded.grammarProgress)
        XCTAssertNil(decoded.wordBooksProgress)
        XCTAssertTrue(decoded.lookupHistory.isEmpty)
        let merged = LocalCommunityEngine.mergeCheckInDateSets(local: ["2026-12-15"], incoming: decoded.checkInDates)
        XCTAssertEqual(merged, ["2026-12-12", "2026-12-14", "2026-12-15"])
    }

    func testSchema3BackupIncludesGrammarWordBooksAndLookupHistoryAndRestoresSafely() throws {
        let suiteName = "pangyi.backup.v3.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let grammarSnap = GrammarProgressSnapshot(
            progressByLessonID: ["l1": GrammarLessonProgress(lessonID: "l1", latestCorrectnessByQuestionID: ["q1": true], selectedIndexByQuestionID: ["q1": 0])],
            lastVisitedLessonID: "l1"
        )
        let wbSnap = WordBooksProgressSnapshot(
            shelfBookIDs: ["a1-core"],
            activeBookID: "a1-core",
            preferredRoundSize: .ten,
            progressByBookID: ["a1-core": WordBookProgress(bookID: "a1-core", masteredWordIDs: ["w1"], wrongWordIDs: ["w2"])]
        )
        let history = [LookupHistoryEntry(lemma: "книга", chineseMeaning: "书")]
        let items = [StudyItem(id: "word:kniga", kind: .word, russianText: "книга", chineseMeaning: "书")]

        let bundle = LocalBackupBundle.make(
            items: items,
            checkInDates: ["2026-12-15"],
            teams: [LocalTeamGoal(id: "t1", name: "测试组", targetWords: 30, noteZh: "本地")],
            grammarProgress: grammarSnap,
            wordBooksProgress: wbSnap,
            lookupHistory: history
        )
        XCTAssertEqual(bundle.schemaVersion, 3)

        let decoded = try LocalBackupBundle.decode(from: Data(bundle.encodedJSON().utf8))
        XCTAssertEqual(decoded.grammarProgress?.lastVisitedLessonID, "l1")
        XCTAssertEqual(decoded.wordBooksProgress?.activeBookID, "a1-core")
        XCTAssertEqual(decoded.lookupHistory.first?.lemma, "книга")

        let repo = StudyRepository(persistence: InMemoryStudyPersistence())
        LocalCommunityEngine.restoreBackup(decoded, into: repo, defaults: defaults)
        XCTAssertTrue(repo.contains(id: "word:kniga"))
        XCTAssertEqual(GrammarCourseProgressState.load(from: defaults).lastVisitedLessonID, "l1")
        XCTAssertEqual(WordBooksMemoryState.load(from: defaults).activeBookID, "a1-core")
        XCTAssertEqual(LookupHistoryStore.load(defaults: defaults).first?.lemma, "книга")
    }
}
