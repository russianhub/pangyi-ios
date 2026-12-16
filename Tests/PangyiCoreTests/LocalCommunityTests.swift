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
        XCTAssertEqual(bundle.schemaVersion, 5)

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

func testBackupSchema4RoundTripMergeAndBackwardCompatibility() throws {
        let suiteName = "pangyi.test.backup.schema4.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Pre-existing local data that must NOT be wiped on import
        _ = DictationMistakesStore.recordWrong(itemID: "local-d1", defaults: defaults)
        _ = ReadingClozeProgressStore.record(articleID: "art-local", clozeID: "c1", selectedIndex: 1, isCorrect: true, defaults: defaults)
        _ = SpellingProgressStore.recordAnswered(bookID: "book-local", wordID: "wl1", defaults: defaults)

        let incoming = LocalBackupBundle.make(
            items: [StudyItem(id: "word:dom", kind: .word, russianText: "дом", chineseMeaning: "家")],
            checkInDates: ["2026-12-16"],
            teams: [LocalTeamGoal(id: "t-new", name: "新组", targetWords: 30, noteZh: "本机")],
            dictationMistakeIDs: ["remote-d2"],
            readingClozeProgress: ["art-2": ["c2": ReadingClozeAnswer(selectedIndex: 0, isCorrect: true)]],
            spellingProgress: SpellingProgressSnapshot(lastBookID: "book-a1", answeredWordIDsByBookID: ["book-a1": ["w1"]]),
            pronunciationRecentScores: [PronunciationScoreEntry(phraseID: "p1", phraseText: "Приве́т", score: 88)],
            simultaneousHistory: [RehearsalSubtitleEntry(sourceText: "Приве́т", translatedText: "你好", sourceLanguage: .russian)],
            mixedSpeechRate: 0.48,
            dialoguePartnerLastScenarioID: "cafe-1"
        )
        XCTAssertEqual(incoming.schemaVersion, 5)

        let json = incoming.encodedJSON()
        let decoded = try LocalBackupBundle.decode(from: Data(json.utf8))
        XCTAssertEqual(decoded.schemaVersion, 5)
        XCTAssertEqual(decoded.dictationMistakeIDs, ["remote-d2"])
        XCTAssertEqual(decoded.mixedSpeechRate, 0.48)
        XCTAssertEqual(decoded.dialoguePartnerLastScenarioID, "cafe-1")

        let repo = StudyRepository(persistence: InMemoryStudyPersistence())
        LocalCommunityEngine.restoreBackup(decoded, into: repo, defaults: defaults)
        XCTAssertEqual(Set(DictationMistakesStore.load(defaults: defaults)), Set(["local-d1", "remote-d2"]))
        XCTAssertNotNil(ReadingClozeProgressStore.load(articleID: "art-local", defaults: defaults)["c1"])
        XCTAssertNotNil(ReadingClozeProgressStore.load(articleID: "art-2", defaults: defaults)["c2"])
        XCTAssertEqual(SpellingProgressStore.answeredIDs(for: "book-local", defaults: defaults), Set(["wl1"]))
        XCTAssertEqual(SpellingProgressStore.answeredIDs(for: "book-a1", defaults: defaults), Set(["w1"]))
        XCTAssertEqual(PronunciationRecentScoresStore.load(defaults: defaults).first?.score, 88)
        XCTAssertEqual(SimultaneousHistoryStore.load(defaults: defaults).first?.russianText, "Приве́т")
        XCTAssertEqual(MixedSpeechSpeedStore.loadRate(defaults: defaults), 0.48, accuracy: 0.001)
        XCTAssertEqual(DialoguePartnerScenarioStore.loadLastScenarioID(defaults: defaults), "cafe-1")

        // Schema 1 & 3 backward compatibility (missing schema 4 fields default to empty/nil)
        let v1JSON = #"{"version":1,"deviceOnly":true,"generatedAtISO":"2026-01-01T00:00:00Z","items":[],"checkInDates":["2026-01-01"],"teams":[]}"#
        let v1Decoded = try LocalBackupBundle.decode(from: Data(v1JSON.utf8))
        XCTAssertEqual(v1Decoded.schemaVersion, 1)
        XCTAssertTrue(v1Decoded.dictationMistakeIDs.isEmpty)
        XCTAssertNil(v1Decoded.mixedSpeechRate)

        let v3JSON = #"{"schemaVersion":3,"version":1,"deviceOnly":true,"generatedAtISO":"2026-05-01T00:00:00Z","items":[],"checkInDates":[],"teams":[],"lookupHistory":[]}"#
        let v3Decoded = try LocalBackupBundle.decode(from: Data(v3JSON.utf8))
        XCTAssertEqual(v3Decoded.schemaVersion, 3)
        XCTAssertTrue(v3Decoded.readingClozeProgress.isEmpty)
        XCTAssertNil(v3Decoded.dialoguePartnerLastScenarioID)
    }

func testBackupSchema5RoundTripMergeAndSchema1To4Compat() throws {
        let suiteName = "pangyi.test.backup.schema5.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        _ = VocabDrillsProgressStore.recordWrong(wordID: "local-w1", defaults: defaults)
        _ = CaseDeclensionWrongStore.recordWrong(questionID: "local-c1", defaults: defaults)

        let incoming = LocalBackupBundle.make(
            items: [],
            checkInDates: ["2026-12-16"],
            teams: [],
            vocabDrillsProgress: VocabDrillsProgressSnapshot(lastModeRaw: "pairing", wrongWordIDs: ["remote-w2"]),
            wordGamesBestScores: WordGamesBestScores(bestScrambleSeconds: 8, bestTimedScore: 50, bestSpotErrorScore: 30),
            typingRecentSpeeds: [TypingSpeedRecord(cpm: 145)],
            readingNotes: [],
            caseDeclensionWrongIDs: ["remote-c2"],
            verbMotionWrongIDs: ["vm-1-idti-directed"],
            prepositionCaseWrongIDs: ["prep-1-bez"],
            speakingScenarioScores: ["restaurant": 90],
            completedTeamTaskIDs: ["local-team-a1:collect-1"]
        )
        XCTAssertEqual(incoming.schemaVersion, 5)

        let data = Data(incoming.encodedJSON().utf8)
        let decoded = try LocalBackupBundle.decode(from: data)
        XCTAssertEqual(decoded.schemaVersion, 5)

        let repo = StudyRepository(persistence: InMemoryStudyPersistence())
        LocalCommunityEngine.restoreBackup(decoded, into: repo, defaults: defaults)

        XCTAssertEqual(Set(VocabDrillsProgressStore.load(defaults: defaults).wrongWordIDs), Set(["local-w1", "remote-w2"]))
        XCTAssertEqual(WordGamesBestStore.load(defaults: defaults).bestTimedScore, 50)
        XCTAssertEqual(TypingRecentSpeedsStore.load(defaults: defaults).first?.cpm, 145)
        XCTAssertEqual(Set(CaseDeclensionWrongStore.load(defaults: defaults)), Set(["local-c1", "remote-c2"]))
        XCTAssertEqual(VerbMotionWrongStore.load(defaults: defaults), ["vm-1-idti-directed"])
        XCTAssertEqual(PrepositionCaseWrongStore.load(defaults: defaults), ["prep-1-bez"])
        XCTAssertEqual(SpeakingScenarioScoreStore.lastScore(for: "restaurant", defaults: defaults), 90)
        XCTAssertTrue(LocalTeamTasksStore.loadCompletedIDs(defaults: defaults).contains("local-team-a1:collect-1"))

        // Schema 4 JSON without schema 5 fields still decodes cleanly
        let v4JSON = #"{"schemaVersion":4,"version":1,"deviceOnly":true,"generatedAtISO":"2026-12-01T00:00:00Z","items":[],"checkInDates":[],"teams":[],"dictationMistakeIDs":["d1"]}"#
        let v4Decoded = try LocalBackupBundle.decode(from: Data(v4JSON.utf8))
        XCTAssertEqual(v4Decoded.schemaVersion, 4)
        XCTAssertEqual(v4Decoded.dictationMistakeIDs, ["d1"])
        XCTAssertTrue(v4Decoded.typingRecentSpeeds.isEmpty)
        XCTAssertTrue(v4Decoded.caseDeclensionWrongIDs.isEmpty)
    }

    func testBackupValidationRejectsFutureSchemaOversizeAndDuplicateIDsAndComputesPreview() throws {
        let suiteName = "pangyi.test.backup.g06.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let futureJSON = Data(#"{"schemaVersion":99,"version":1,"deviceOnly":true,"generatedAtISO":"2026-12-16T00:00:00Z","items":[],"checkInDates":[],"teams":[]}"#.utf8)
        XCTAssertThrowsError(try LocalBackupBundle.decodeValidated(from: futureJSON)) { err in
            XCTAssertEqual(err as? LocalBackupValidationError, .unsupportedSchemaVersion(99))
        }

        let dupJSON = Data(#"{"schemaVersion":5,"version":1,"deviceOnly":true,"generatedAtISO":"2026-12-16T00:00:00Z","items":[{"id":"w1","kind":"word","russianText":"дом","chineseMeaning":"家","createdAt":"2026-12-16T00:00:00Z","reviewState":{"intervalDays":1,"streak":0,"dueAt":"2026-12-16T00:00:00Z"}},{"id":"w1","kind":"word","russianText":"мир","chineseMeaning":"世界","createdAt":"2026-12-16T00:00:00Z","reviewState":{"intervalDays":1,"streak":0,"dueAt":"2026-12-16T00:00:00Z"}}],"checkInDates":[],"teams":[]}"#.utf8)
        XCTAssertThrowsError(try LocalBackupBundle.decodeValidated(from: dupJSON)) { err in
            XCTAssertEqual(err as? LocalBackupValidationError, .duplicateItemID("w1"))
        }

        let badDateJSON = Data(#"{"schemaVersion":5,"version":1,"deviceOnly":true,"generatedAtISO":"2026-12-16T00:00:00Z","items":[],"checkInDates":["2026/12/16"],"teams":[]}"#.utf8)
        XCTAssertThrowsError(try LocalBackupBundle.decodeValidated(from: badDateJSON)) { err in
            XCTAssertEqual(err as? LocalBackupValidationError, .invalidDate("2026/12/16"))
        }

        let repo = StudyRepository(persistence: InMemoryStudyPersistence())
        repo.upsertFavorite(StudyItem(id: "existing-1", kind: .word, russianText: "книга", chineseMeaning: "书"))
        let bundle = LocalBackupBundle.make(
            items: [
                StudyItem(id: "existing-1", kind: .word, russianText: "книга", chineseMeaning: "书"),
                StudyItem(id: "new-2", kind: .word, russianText: "вода", chineseMeaning: "水")
            ],
            checkInDates: ["2026-12-16"],
            teams: []
        )
        let preview = LocalCommunityEngine.previewBackup(bundle, against: repo, defaults: defaults)
        XCTAssertEqual(preview.newItemsCount, 1)
        XCTAssertEqual(preview.existingItemsCount, 1)
        XCTAssertEqual(preview.newCheckInDaysCount, 1)
    }
}
