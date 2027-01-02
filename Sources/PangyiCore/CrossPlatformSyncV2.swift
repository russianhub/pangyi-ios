import Foundation

// MARK: - Unified Cross-Platform Sync Schema v2 (iOS <-> Android)

public struct SyncProfileV2: Codable, Equatable, Sendable {
    public var displayName: String
    public var avatarId: String
    public var studyGoal: String
    public var mottoRu: String
    public var isAnonymousOnBoard: Bool
    public var updatedAtISO: String

    public init(
        displayName: String = "",
        avatarId: String = "matryoshka",
        studyGoal: String = "cet4",
        mottoRu: String = "Терпе́ние и труд всё перетру́т",
        isAnonymousOnBoard: Bool = true,
        updatedAtISO: String = ""
    ) {
        self.displayName = displayName
        self.avatarId = avatarId
        self.studyGoal = studyGoal
        self.mottoRu = mottoRu
        self.isAnonymousOnBoard = isAnonymousOnBoard
        self.updatedAtISO = updatedAtISO
    }
}

public struct SyncVocabEntryV2: Codable, Equatable, Sendable {
    public var id: String
    public var lemma: String
    public var stress: String
    public var gloss: String
    public var stage: Int
    public var nextReviewEpochDay: Int64
    public var correctCount: Int
    public var wrongCount: Int
    public var updatedAtISO: String

    public init(
        id: String,
        lemma: String,
        stress: String = "",
        gloss: String = "",
        stage: Int = 0,
        nextReviewEpochDay: Int64 = 0,
        correctCount: Int = 0,
        wrongCount: Int = 0,
        updatedAtISO: String = ""
    ) {
        self.id = id
        self.lemma = lemma
        self.stress = stress
        self.gloss = gloss
        self.stage = stage
        self.nextReviewEpochDay = nextReviewEpochDay
        self.correctCount = correctCount
        self.wrongCount = wrongCount
        self.updatedAtISO = updatedAtISO
    }
}

public struct SyncSentenceEntryV2: Codable, Equatable, Sendable {
    public var id: String
    public var russianText: String
    public var stressedText: String
    public var chineseMeaning: String
    public var contextSentence: String
    public var updatedAtISO: String

    public init(
        id: String,
        russianText: String,
        stressedText: String = "",
        chineseMeaning: String = "",
        contextSentence: String = "",
        updatedAtISO: String = ""
    ) {
        self.id = id
        self.russianText = russianText
        self.stressedText = stressedText
        self.chineseMeaning = chineseMeaning
        self.contextSentence = contextSentence
        self.updatedAtISO = updatedAtISO
    }
}

public struct SyncWordbookProgressV2: Codable, Equatable, Sendable {
    public var bookId: String
    public var learnedIds: [String]
    public var masteredIds: [String]
    public var lastIndex: Int
    public var updatedAtISO: String

    public init(
        bookId: String,
        learnedIds: [String] = [],
        masteredIds: [String] = [],
        lastIndex: Int = 0,
        updatedAtISO: String = ""
    ) {
        self.bookId = bookId
        self.learnedIds = learnedIds
        self.masteredIds = masteredIds
        self.lastIndex = lastIndex
        self.updatedAtISO = updatedAtISO
    }
}

public struct SyncExamScoreV2: Codable, Equatable, Sendable {
    public var examId: String
    public var score: Int
    public var total: Int
    public var completedAtISO: String

    public init(examId: String, score: Int, total: Int, completedAtISO: String = "") {
        self.examId = examId
        self.score = score
        self.total = total
        self.completedAtISO = completedAtISO
    }
}

public struct SyncReadingProgressV2: Codable, Equatable, Sendable {
    public var articleId: String
    public var percent: Int
    public var completed: Bool
    public var updatedAtISO: String

    public init(articleId: String, percent: Int = 0, completed: Bool = false, updatedAtISO: String = "") {
        self.articleId = articleId
        self.percent = percent
        self.completed = completed
        self.updatedAtISO = updatedAtISO
    }
}

public struct SyncReadingNoteV2: Codable, Equatable, Sendable {
    public var id: String
    public var articleId: String
    public var quote: String
    public var note: String
    public var updatedAtISO: String

    public init(id: String, articleId: String, quote: String = "", note: String = "", updatedAtISO: String = "") {
        self.id = id
        self.articleId = articleId
        self.quote = quote
        self.note = note
        self.updatedAtISO = updatedAtISO
    }
}

public struct SyncTombstoneEntry: Codable, Equatable, Sendable {
    public var id: String
    public var deletedAtISO: String

    public init(id: String, deletedAtISO: String) {
        self.id = id
        self.deletedAtISO = deletedAtISO
    }
}

public struct SyncTombstonesV2: Codable, Equatable, Sendable {
    public var vocab: [SyncTombstoneEntry]
    public var sentences: [SyncTombstoneEntry]
    public var notes: [SyncTombstoneEntry]
    public var examWrong: [SyncTombstoneEntry]

    public init(
        vocab: [SyncTombstoneEntry] = [],
        sentences: [SyncTombstoneEntry] = [],
        notes: [SyncTombstoneEntry] = [],
        examWrong: [SyncTombstoneEntry] = []
    ) {
        self.vocab = vocab
        self.sentences = sentences
        self.notes = notes
        self.examWrong = examWrong
    }
}

public struct SyncGoalsV2: Codable, Equatable, Sendable {
    public var dailyReviewGoal: Int
    public var ebbinghausIntensity: String
    public var leaderboardScore: Int
    public var updatedAtISO: String

    public init(
        dailyReviewGoal: Int = 15,
        ebbinghausIntensity: String = "STANDARD",
        leaderboardScore: Int = 0,
        updatedAtISO: String = ""
    ) {
        self.dailyReviewGoal = dailyReviewGoal
        self.ebbinghausIntensity = ebbinghausIntensity
        self.leaderboardScore = leaderboardScore
        self.updatedAtISO = updatedAtISO
    }
}

public struct PangyiUnifiedSyncV2: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var platform: String
    public var generatedAtISO: String
    public var profile: SyncProfileV2
    public var savedWords: [SyncVocabEntryV2]
    public var favoriteSentences: [SyncSentenceEntryV2]
    public var wordbookProgress: [String: SyncWordbookProgressV2]
    public var examWrongIds: [String]
    public var examScores: [SyncExamScoreV2]
    public var readingProgress: [String: SyncReadingProgressV2]
    public var readingNotes: [SyncReadingNoteV2]
    public var studyHeatmap: [String: Int]
    public var checkInDates: [String]
    public var focusDailySeconds: [String: Int]
    public var focusTotalSeconds: Int
    public var unlockedAchievements: [String]
    public var recentSearches: [String]
    public var goals: SyncGoalsV2
    public var tombstones: SyncTombstonesV2

    public init(
        schemaVersion: Int = 2,
        platform: String = "ios",
        generatedAtISO: String = "",
        profile: SyncProfileV2 = SyncProfileV2(),
        savedWords: [SyncVocabEntryV2] = [],
        favoriteSentences: [SyncSentenceEntryV2] = [],
        wordbookProgress: [String: SyncWordbookProgressV2] = [:],
        examWrongIds: [String] = [],
        examScores: [SyncExamScoreV2] = [],
        readingProgress: [String: SyncReadingProgressV2] = [:],
        readingNotes: [SyncReadingNoteV2] = [],
        studyHeatmap: [String: Int] = [:],
        checkInDates: [String] = [],
        focusDailySeconds: [String: Int] = [:],
        focusTotalSeconds: Int = 0,
        unlockedAchievements: [String] = [],
        recentSearches: [String] = [],
        goals: SyncGoalsV2 = SyncGoalsV2(),
        tombstones: SyncTombstonesV2 = SyncTombstonesV2()
    ) {
        self.schemaVersion = schemaVersion
        self.platform = platform
        self.generatedAtISO = generatedAtISO
        self.profile = profile
        self.savedWords = savedWords
        self.favoriteSentences = favoriteSentences
        self.wordbookProgress = wordbookProgress
        self.examWrongIds = examWrongIds
        self.examScores = examScores
        self.readingProgress = readingProgress
        self.readingNotes = readingNotes
        self.studyHeatmap = studyHeatmap
        self.checkInDates = checkInDates
        self.focusDailySeconds = focusDailySeconds
        self.focusTotalSeconds = focusTotalSeconds
        self.unlockedAchievements = unlockedAchievements
        self.recentSearches = recentSearches
        self.goals = goals
        self.tombstones = tombstones
    }
}

public struct CrossPlatformSyncV2Outcome: Equatable, Sendable {
    public let detectedFormat: String
    public let addedItemsCount: Int
    public let deletedItemsCount: Int
    public let addedCheckInDaysCount: Int
    public let mergedSnapshot: PangyiUnifiedSyncV2
}

// MARK: - Authorization & State Persistence

public enum CrossPlatformSyncAuthStore {
    public static let authorizedKey = "pangyi.cloud.syncAuthorized.v2"
    public static let revisionKey = "pangyi.cloud.syncRevision.v2"
    public static let lastSyncedUserIdKey = "pangyi.cloud.lastSyncedUserId.v2"
    public static let deviceIdKey = "pangyi.cloud.deviceId.v2"
    public static let tombstonesKey = "pangyi.cloud.tombstones.v2"
    public static let extraExamScoresKey = "pangyi.cloud.examScores.v2"
    public static let extraAchievementsKey = "pangyi.cloud.achievements.v2"
    public static let extraReadingProgressKey = "pangyi.cloud.readingProgress.v2"

    public static func isAuthorized(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: authorizedKey)
    }

    public static func setAuthorized(_ value: Bool, defaults: UserDefaults = .standard) {
        defaults.set(value, forKey: authorizedKey)
    }

    public static func revision(defaults: UserDefaults = .standard) -> Int {
        defaults.integer(forKey: revisionKey)
    }

    public static func setRevision(_ rev: Int, defaults: UserDefaults = .standard) {
        defaults.set(max(0, rev), forKey: revisionKey)
    }

    public static func lastSyncedUserId(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: lastSyncedUserIdKey) ?? ""
    }

    public static func setLastSyncedUserId(_ uid: String, defaults: UserDefaults = .standard) {
        defaults.set(uid, forKey: lastSyncedUserIdKey)
    }

    public static func resetAccountState(defaults: UserDefaults = .standard) {
        defaults.set(false, forKey: authorizedKey)
        defaults.set(0, forKey: revisionKey)
        defaults.set("", forKey: lastSyncedUserIdKey)
        defaults.removeObject(forKey: tombstonesKey)
    }

    public static func deviceId(defaults: UserDefaults = .standard) -> String {
        if let existing = defaults.string(forKey: deviceIdKey), !existing.isEmpty {
            return existing
        }
        let fresh = "ios_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)
        defaults.set(fresh, forKey: deviceIdKey)
        return fresh
    }

    public static func loadTombstones(defaults: UserDefaults = .standard) -> SyncTombstonesV2 {
        guard let data = defaults.data(forKey: tombstonesKey),
              let decoded = try? JSONDecoder().decode(SyncTombstonesV2.self, from: data) else {
            return SyncTombstonesV2()
        }
        return decoded
    }

    public static func saveTombstones(_ tombstones: SyncTombstonesV2, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(tombstones) {
            defaults.set(data, forKey: tombstonesKey)
        }
    }

    public static func recordVocabTombstone(id: String, nowISO: String = ISO8601DateFormatter().string(from: Date()), defaults: UserDefaults = .standard) {
        let key = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return }
        var t = loadTombstones(defaults: defaults)
        t.vocab.removeAll { $0.id.lowercased() == key }
        t.vocab.append(SyncTombstoneEntry(id: key, deletedAtISO: nowISO))
        saveTombstones(t, defaults: defaults)
    }
}

// MARK: - Unified v2 Merge Engine

public enum CrossPlatformSyncV2Engine {
    public static func mergeSnapshots(
        local: PangyiUnifiedSyncV2,
        remote: PangyiUnifiedSyncV2,
        nowISO: String = ISO8601DateFormatter().string(from: Date())
    ) -> PangyiUnifiedSyncV2 {
        let mergedTombstones = SyncTombstonesV2(
            vocab: mergeTombstoneList(local.tombstones.vocab, remote.tombstones.vocab),
            sentences: mergeTombstoneList(local.tombstones.sentences, remote.tombstones.sentences),
            notes: mergeTombstoneList(local.tombstones.notes, remote.tombstones.notes),
            examWrong: mergeTombstoneList(local.tombstones.examWrong, remote.tombstones.examWrong)
        )

        let vocabTombMap = Dictionary(uniqueKeysWithValues: mergedTombstones.vocab.map { ($0.id.lowercased(), $0.deletedAtISO) })
        let sentTombMap = Dictionary(uniqueKeysWithValues: mergedTombstones.sentences.map { ($0.id.lowercased(), $0.deletedAtISO) })
        let noteTombMap = Dictionary(uniqueKeysWithValues: mergedTombstones.notes.map { ($0.id.lowercased(), $0.deletedAtISO) })
        let wrongTombSet = Set(mergedTombstones.examWrong.map { $0.id.lowercased() })

        // 1. Profile (LWW)
        let mergedProfile: SyncProfileV2
        if remote.profile.updatedAtISO > local.profile.updatedAtISO && !remote.profile.displayName.isEmpty {
            mergedProfile = remote.profile
        } else {
            mergedProfile = local.profile.displayName.isEmpty ? remote.profile : local.profile
        }

        // 2. Saved Words + SRS (max progress, bounded stage/counters, respecting newer tombstones)
        var vocabByKey: [String: SyncVocabEntryV2] = [:]
        for rawItem in local.savedWords + remote.savedWords {
            let cleanLemma = rawItem.lemma.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = cleanLemma.lowercased()
            guard !key.isEmpty else { continue }
            let item = SyncVocabEntryV2(
                id: rawItem.id.trimmingCharacters(in: .whitespacesAndNewlines),
                lemma: cleanLemma,
                stress: rawItem.stress.trimmingCharacters(in: .whitespacesAndNewlines),
                gloss: rawItem.gloss.trimmingCharacters(in: .whitespacesAndNewlines),
                stage: min(max(rawItem.stage, 0), 7),
                nextReviewEpochDay: max(rawItem.nextReviewEpochDay, 0),
                correctCount: max(rawItem.correctCount, 0),
                wrongCount: max(rawItem.wrongCount, 0),
                updatedAtISO: rawItem.updatedAtISO
            )
            if let existing = vocabByKey[key] {
                vocabByKey[key] = SyncVocabEntryV2(
                    id: existing.id.isEmpty ? item.id : existing.id,
                    lemma: existing.lemma,
                    stress: existing.stress.isEmpty ? item.stress : existing.stress,
                    gloss: existing.gloss.isEmpty ? item.gloss : existing.gloss,
                    stage: min(max(max(existing.stage, item.stage), 0), 7),
                    nextReviewEpochDay: max(existing.nextReviewEpochDay, item.nextReviewEpochDay),
                    correctCount: max(existing.correctCount, item.correctCount),
                    wrongCount: max(existing.wrongCount, item.wrongCount),
                    updatedAtISO: max(existing.updatedAtISO, item.updatedAtISO)
                )
            } else {
                vocabByKey[key] = item
            }
        }
        let mergedWords = vocabByKey.values.filter { entry in
            let lemmaKey = entry.lemma.lowercased()
            let idKey = entry.id.lowercased()
            let delISO = vocabTombMap[lemmaKey] ?? vocabTombMap[idKey]
            guard let delISO else { return true }
            return entry.updatedAtISO > delISO
        }.sorted { $0.lemma.lowercased() < $1.lemma.lowercased() }

        // 3. Favorite Sentences (dedup + tombstones)
        var sentByKey: [String: SyncSentenceEntryV2] = [:]
        for s in local.favoriteSentences + remote.favoriteSentences {
            let key = s.russianText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            if let existing = sentByKey[key] {
                sentByKey[key] = s.updatedAtISO > existing.updatedAtISO ? s : existing
            } else {
                sentByKey[key] = s
            }
        }
        let mergedSentences = sentByKey.values.filter { s in
            let delISO = sentTombMap[s.id.lowercased()] ?? sentTombMap[s.russianText.lowercased()]
            guard let delISO else { return true }
            return s.updatedAtISO > delISO
        }.sorted { $0.russianText < $1.russianText }

        // 4. Wordbook Progress (set union + max index)
        var mergedBooks = local.wordbookProgress
        for (bookId, inc) in remote.wordbookProgress {
            if let cur = mergedBooks[bookId] {
                mergedBooks[bookId] = SyncWordbookProgressV2(
                    bookId: bookId,
                    learnedIds: Array(Set(cur.learnedIds).union(inc.learnedIds)).sorted(),
                    masteredIds: Array(Set(cur.masteredIds).union(inc.masteredIds)).sorted(),
                    lastIndex: max(cur.lastIndex, inc.lastIndex),
                    updatedAtISO: max(cur.updatedAtISO, inc.updatedAtISO)
                )
            } else {
                mergedBooks[bookId] = inc
            }
        }

        // 5. Exam Wrong IDs & Exam Scores
        let mergedExamWrong = Array(Set(local.examWrongIds).union(remote.examWrongIds))
            .filter { !wrongTombSet.contains($0.lowercased()) }
            .sorted()
        var scoreByKey: [String: SyncExamScoreV2] = [:]
        for sc in local.examScores + remote.examScores {
            let key = "\(sc.examId)#\(sc.completedAtISO)"
            if let cur = scoreByKey[key] {
                if sc.score > cur.score { scoreByKey[key] = sc }
            } else {
                scoreByKey[key] = sc
            }
        }
        let mergedExamScores = scoreByKey.values.sorted { $0.completedAtISO > $1.completedAtISO }

        // 6. Reading Progress & Notes
        var mergedReadingProgress = local.readingProgress
        for (aid, inc) in remote.readingProgress {
            if let cur = mergedReadingProgress[aid] {
                mergedReadingProgress[aid] = SyncReadingProgressV2(
                    articleId: aid,
                    percent: max(cur.percent, inc.percent),
                    completed: cur.completed || inc.completed,
                    updatedAtISO: max(cur.updatedAtISO, inc.updatedAtISO)
                )
            } else {
                mergedReadingProgress[aid] = inc
            }
        }
        var notesById: [String: SyncReadingNoteV2] = [:]
        for n in local.readingNotes + remote.readingNotes {
            guard !n.id.isEmpty else { continue }
            if let cur = notesById[n.id] {
                notesById[n.id] = n.updatedAtISO >= cur.updatedAtISO ? n : cur
            } else {
                notesById[n.id] = n
            }
        }
        let mergedNotes = notesById.values.filter { n in
            guard let delISO = noteTombMap[n.id.lowercased()] else { return true }
            return n.updatedAtISO > delISO
        }.sorted { $0.updatedAtISO > $1.updatedAtISO }

        // 7. Heatmap, Check-in Dates, Focus Time, Achievements
        var mergedHeatmap = local.studyHeatmap
        for (k, v) in remote.studyHeatmap {
            mergedHeatmap[k] = max(mergedHeatmap[k] ?? 0, v)
        }
        let mergedCheckIns = Array(Set(local.checkInDates).union(remote.checkInDates)).sorted()
        var mergedFocusDaily = local.focusDailySeconds
        for (k, v) in remote.focusDailySeconds {
            mergedFocusDaily[k] = max(mergedFocusDaily[k] ?? 0, v)
        }
        let dailySum = mergedFocusDaily.values.reduce(0, +)
        let mergedFocusTotal = max(max(local.focusTotalSeconds, remote.focusTotalSeconds), dailySum)
        let mergedAchievements = Array(Set(local.unlockedAchievements).union(remote.unlockedAchievements)).sorted()

        // 8. Recent Searches & Goals
        var seenSearch = Set<String>()
        let mergedSearches = (local.recentSearches + remote.recentSearches).filter { q in
            let clean = q.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return false }
            return seenSearch.insert(clean.lowercased()).inserted
        }.prefix(50)

        let mergedGoals: SyncGoalsV2
        if remote.goals.updatedAtISO > local.goals.updatedAtISO {
            mergedGoals = SyncGoalsV2(
                dailyReviewGoal: remote.goals.dailyReviewGoal,
                ebbinghausIntensity: remote.goals.ebbinghausIntensity,
                leaderboardScore: max(local.goals.leaderboardScore, remote.goals.leaderboardScore),
                updatedAtISO: remote.goals.updatedAtISO
            )
        } else {
            mergedGoals = SyncGoalsV2(
                dailyReviewGoal: local.goals.dailyReviewGoal,
                ebbinghausIntensity: local.goals.ebbinghausIntensity,
                leaderboardScore: max(local.goals.leaderboardScore, remote.goals.leaderboardScore),
                updatedAtISO: max(local.goals.updatedAtISO, remote.goals.updatedAtISO)
            )
        }

        return PangyiUnifiedSyncV2(
            schemaVersion: 2,
            platform: "ios",
            generatedAtISO: nowISO,
            profile: mergedProfile,
            savedWords: mergedWords,
            favoriteSentences: mergedSentences,
            wordbookProgress: mergedBooks,
            examWrongIds: mergedExamWrong,
            examScores: mergedExamScores,
            readingProgress: mergedReadingProgress,
            readingNotes: mergedNotes,
            studyHeatmap: mergedHeatmap,
            checkInDates: mergedCheckIns,
            focusDailySeconds: mergedFocusDaily,
            focusTotalSeconds: mergedFocusTotal,
            unlockedAchievements: mergedAchievements,
            recentSearches: Array(mergedSearches),
            goals: mergedGoals,
            tombstones: mergedTombstones
        )
    }

    public static func exportCurrent(
        store: StudyRepository,
        defaults: UserDefaults = .standard,
        now: Date = Date()
    ) -> PangyiUnifiedSyncV2 {
        let iso = ISO8601DateFormatter()
        let nowISO = iso.string(from: now)
        let items = store.allItems()

        let words: [SyncVocabEntryV2] = items.filter { $0.kind == .word }.map { item in
            let epochDay = Int64(floor(item.reviewState.dueAt.timeIntervalSince1970 / 86_400.0))
            return SyncVocabEntryV2(
                id: item.id,
                lemma: item.lemma ?? item.russianText,
                stress: item.stressedText ?? item.russianText,
                gloss: item.chineseMeaning,
                stage: item.reviewState.streak,
                nextReviewEpochDay: epochDay,
                correctCount: item.reviewState.streak,
                wrongCount: 0,
                updatedAtISO: iso.string(from: item.createdAt)
            )
        }

        let sentences: [SyncSentenceEntryV2] = items.filter { $0.kind == .sentence }.map { item in
            SyncSentenceEntryV2(
                id: item.id,
                russianText: item.russianText,
                stressedText: item.stressedText ?? item.russianText,
                chineseMeaning: item.chineseMeaning,
                contextSentence: item.contextSentence ?? "",
                updatedAtISO: iso.string(from: item.createdAt)
            )
        }

        let checkInDates = StudyRecordsEngine.loadCheckInDates(defaults: defaults)
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        var heatmap: [String: Int] = [:]
        for d in checkInDates {
            if let parsed = formatter.date(from: d) {
                let epochDay = Int64(floor(parsed.timeIntervalSince1970 / 86_400.0))
                heatmap[String(epochDay)] = max(1, heatmap[String(epochDay)] ?? 0)
            }
        }

        let notes = ReadingNotesStore.loadReadingNotes(defaults: defaults).map { n in
            SyncReadingNoteV2(
                id: n.id,
                articleId: n.articleID,
                quote: n.excerptRu,
                note: n.noteText,
                updatedAtISO: iso.string(from: n.updatedAt)
            )
        }

        let recentSearches = LookupHistoryStore.load(defaults: defaults).map(\.lemma)
        let focusTracker = StudyFocusTracker(defaults: defaults)
        let focusTotal = focusTracker.totalSeconds()

        let displayName = defaults.string(forKey: "pangyi.cloud.displayName")
            ?? defaults.string(forKey: "pangyi.cloud.username") ?? ""
        let score = words.count * 10 + checkInDates.count * 25 + (focusTotal / 60) * 2

        let extraExamScores: [SyncExamScoreV2] = {
            guard let data = defaults.data(forKey: CrossPlatformSyncAuthStore.extraExamScoresKey),
                  let decoded = try? JSONDecoder().decode([SyncExamScoreV2].self, from: data) else { return [] }
            return decoded
        }()
        let extraAchievements = defaults.stringArray(forKey: CrossPlatformSyncAuthStore.extraAchievementsKey) ?? []
        let extraReadingProgress: [String: SyncReadingProgressV2] = {
            guard let data = defaults.data(forKey: CrossPlatformSyncAuthStore.extraReadingProgressKey),
                  let decoded = try? JSONDecoder().decode([String: SyncReadingProgressV2].self, from: data) else { return [:] }
            return decoded
        }()

        let wbState = WordBooksMemoryState.load(from: defaults)
        var exportedWordbookProgress: [String: SyncWordbookProgressV2] = [:]
        for (bookID, progress) in wbState.progressByBookID {
            let mastered = progress.masteredWordIDs.sorted()
            let learned = progress.masteredWordIDs.union(progress.reviewWordIDs).sorted()
            exportedWordbookProgress[bookID] = SyncWordbookProgressV2(
                bookId: bookID,
                learnedIds: learned,
                masteredIds: mastered,
                lastIndex: learned.count,
                updatedAtISO: nowISO
            )
        }

        let wrongIds = Array(Set(
            CaseDeclensionWrongStore.load(defaults: defaults)
            + VerbMotionWrongStore.load(defaults: defaults)
            + PrepositionCaseWrongStore.load(defaults: defaults)
        )).sorted()

        let appPrefs = AppPreferencesStore.load(defaults: defaults)
        let todayFocus = focusTracker.todaySeconds()
        let todayISO = formatter.string(from: now)
        let focusDaily: [String: Int] = todayFocus > 0 ? [todayISO: todayFocus] : [:]

        return PangyiUnifiedSyncV2(
            schemaVersion: 2,
            platform: "ios",
            generatedAtISO: nowISO,
            profile: SyncProfileV2(displayName: displayName, updatedAtISO: nowISO),
            savedWords: words,
            favoriteSentences: sentences,
            wordbookProgress: exportedWordbookProgress,
            examWrongIds: wrongIds,
            examScores: extraExamScores,
            readingProgress: extraReadingProgress,
            readingNotes: notes,
            studyHeatmap: heatmap,
            checkInDates: checkInDates,
            focusDailySeconds: focusDaily,
            focusTotalSeconds: focusTotal,
            unlockedAchievements: extraAchievements,
            recentSearches: recentSearches,
            goals: SyncGoalsV2(
                dailyReviewGoal: appPrefs.dailyReviewGoal,
                ebbinghausIntensity: appPrefs.ebbinghausIntensity.rawValue.uppercased(),
                leaderboardScore: score,
                updatedAtISO: nowISO
            ),
            tombstones: CrossPlatformSyncAuthStore.loadTombstones(defaults: defaults)
        )
    }

    public static func encodeJSON(_ snapshot: PangyiUnifiedSyncV2) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(snapshot),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    public static func applyRemoteJSON(
        _ rawJSON: String,
        into store: StudyRepository,
        defaults: UserDefaults = .standard
    ) -> CrossPlatformSyncV2Outcome? {
        guard let data = rawJSON.data(using: .utf8) else { return nil }
        let localSnap = exportCurrent(store: store, defaults: defaults)

        var remoteSnap: PangyiUnifiedSyncV2?
        var format = "unified-v2"

        if let v2 = try? JSONDecoder().decode(PangyiUnifiedSyncV2.self, from: data), v2.schemaVersion >= 2 {
            remoteSnap = v2
            format = "unified-v2"
        } else if let v1Bundle = try? LocalBackupBundle.decodeValidated(from: data) {
            format = "ios-v1"
            let beforeCount = store.allItems().count
            let beforeDates = Set(StudyRecordsEngine.loadCheckInDates(defaults: defaults)).count
            LocalCommunityEngine.restoreBackup(v1Bundle, into: store, defaults: defaults)
            let updatedLocal = exportCurrent(store: store, defaults: defaults)
            return CrossPlatformSyncV2Outcome(
                detectedFormat: format,
                addedItemsCount: max(0, store.allItems().count - beforeCount),
                deletedItemsCount: 0,
                addedCheckInDaysCount: max(0, Set(StudyRecordsEngine.loadCheckInDates(defaults: defaults)).count - beforeDates),
                mergedSnapshot: updatedLocal
            )
        }

        guard let remote = remoteSnap else { return nil }
        let merged = mergeSnapshots(local: localSnap, remote: remote)

        // Apply merged words & sentences into StudyRepository
        let existingItems = store.allItems()
        let beforeCount = existingItems.count
        let mergedWordSet = Set(merged.savedWords.map { $0.lemma.lowercased() })
        let mergedSentSet = Set(merged.favoriteSentences.map { $0.russianText.lowercased() })

        var idsToRemove = Set<String>()
        for item in existingItems {
            if item.kind == .word && !mergedWordSet.contains((item.lemma ?? item.russianText).lowercased()) {
                idsToRemove.insert(item.id)
            } else if item.kind == .sentence && !mergedSentSet.contains(item.russianText.lowercased()) {
                idsToRemove.insert(item.id)
            }
        }
        if !idsToRemove.isEmpty {
            store.removeItems(ids: idsToRemove)
        }
        let deletedCount = idsToRemove.count

        var addedCount = 0
        for w in merged.savedWords {
            let dueDate = w.nextReviewEpochDay > 0
                ? Date(timeIntervalSince1970: Double(w.nextReviewEpochDay) * 86_400.0)
                : Date()
            let item = StudyItem(
                id: w.id.isEmpty ? nil : w.id,
                kind: .word,
                russianText: w.lemma,
                stressedText: w.stress.isEmpty ? w.lemma : w.stress,
                lemma: w.lemma,
                chineseMeaning: w.gloss,
                reviewState: ReviewState(dueAt: dueDate, streak: w.stage)
            )
            if store.mergeSyncedItem(item) {
                addedCount += 1
            }
        }

        let existingSentKeys = Set(store.allItems().filter { $0.kind == .sentence }.map { $0.russianText.lowercased() })
        for s in merged.favoriteSentences where !existingSentKeys.contains(s.russianText.lowercased()) {
            let item = StudyItem(
                id: s.id.isEmpty ? nil : s.id,
                kind: .sentence,
                russianText: s.russianText,
                stressedText: s.stressedText.isEmpty ? s.russianText : s.stressedText,
                chineseMeaning: s.chineseMeaning,
                contextSentence: s.contextSentence.isEmpty ? nil : s.contextSentence
            )
            store.upsertFavorite(item)
            addedCount += 1
        }

        // Apply check-in dates
        let beforeDates = Set(StudyRecordsEngine.loadCheckInDates(defaults: defaults))
        let afterDates = Set(LocalCommunityEngine.mergeCheckInDates(merged.checkInDates, defaults: defaults))
        let addedDates = max(0, afterDates.count - beforeDates.count)

        // Apply merged wordbook progress back into WordBooksMemoryState
        if !merged.wordbookProgress.isEmpty {
            var wbState = WordBooksMemoryState.load(from: defaults)
            for (bookID, remoteBook) in merged.wordbookProgress {
                wbState.mergeExternalProgress(
                    bookID: remoteBook.bookId.isEmpty ? bookID : remoteBook.bookId,
                    learnedIDs: remoteBook.learnedIds,
                    masteredIDs: remoteBook.masteredIds
                )
            }
            wbState.save(to: defaults)
        }

        // Apply tombstones & extra v2 domains
        CrossPlatformSyncAuthStore.saveTombstones(merged.tombstones, defaults: defaults)
        if let data = try? JSONEncoder().encode(merged.examScores) {
            defaults.set(data, forKey: CrossPlatformSyncAuthStore.extraExamScoresKey)
        }
        defaults.set(merged.unlockedAchievements, forKey: CrossPlatformSyncAuthStore.extraAchievementsKey)
        if let data = try? JSONEncoder().encode(merged.readingProgress) {
            defaults.set(data, forKey: CrossPlatformSyncAuthStore.extraReadingProgressKey)
        }
        if !merged.profile.displayName.isEmpty {
            defaults.set(merged.profile.displayName, forKey: "pangyi.cloud.displayName")
        }

        // Apply remote review goal & intensity when remote goals are explicitly stamped and newer
        if !remote.goals.updatedAtISO.isEmpty && remote.goals.updatedAtISO >= localSnap.goals.updatedAtISO {
            var updatedPrefs = AppPreferencesStore.load(defaults: defaults)
            if (5...100).contains(merged.goals.dailyReviewGoal) {
                updatedPrefs.dailyReviewGoal = merged.goals.dailyReviewGoal
            }
            switch merged.goals.ebbinghausIntensity.uppercased() {
            case "GENTLE", "RELAXED": updatedPrefs.ebbinghausIntensity = .gentle
            case "STANDARD": updatedPrefs.ebbinghausIntensity = .standard
            case "SPRINT", "INTENSIVE": updatedPrefs.ebbinghausIntensity = .sprint
            default: break
            }
            AppPreferencesStore.save(updatedPrefs, defaults: defaults)
        }

        _ = beforeCount
        return CrossPlatformSyncV2Outcome(
            detectedFormat: format,
            addedItemsCount: addedCount,
            deletedItemsCount: deletedCount,
            addedCheckInDaysCount: addedDates,
            mergedSnapshot: merged
        )
    }

    private static func mergeTombstoneList(_ a: [SyncTombstoneEntry], _ b: [SyncTombstoneEntry]) -> [SyncTombstoneEntry] {
        var map: [String: String] = [:]
        for item in a + b {
            let key = item.id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            if let cur = map[key] {
                if item.deletedAtISO > cur { map[key] = item.deletedAtISO }
            } else {
                map[key] = item.deletedAtISO
            }
        }
        return map.map { SyncTombstoneEntry(id: $0.key, deletedAtISO: $0.value) }
            .sorted { $0.id < $1.id }
    }
}
