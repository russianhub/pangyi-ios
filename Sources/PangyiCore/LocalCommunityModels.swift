import Foundation

public struct LocalBackupSummary: Codable, Equatable, Sendable {
    public let deviceOnly: Bool
    public let savedItemsCount: Int
    public let checkInDaysCount: Int
    public let generatedAtISO: String

    public init(deviceOnly: Bool, savedItemsCount: Int, checkInDaysCount: Int, generatedAtISO: String) {
        self.deviceOnly = deviceOnly
        self.savedItemsCount = savedItemsCount
        self.checkInDaysCount = checkInDaysCount
        self.generatedAtISO = generatedAtISO
    }

    public static func make(items: [StudyItem], checkInDates: [String], now: Date = Date()) -> LocalBackupSummary {
        LocalBackupSummary(
            deviceOnly: true,
            savedItemsCount: items.count,
            checkInDaysCount: Set(checkInDates).count,
            generatedAtISO: ISO8601DateFormatter().string(from: now)
        )
    }

    public func encodedJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}

public struct LocalRankingMilestone: Equatable, Identifiable, Sendable {
    public let id: String
    public let rankLabel: String
    public let titleZh: String
    public let titleRu: String
    public let score: Int
    public let isCurrentUser: Bool

    public init(
        id: String,
        rankLabel: String,
        titleZh: String,
        titleRu: String? = nil,
        score: Int,
        isCurrentUser: Bool
    ) {
        self.id = id
        self.rankLabel = rankLabel
        self.titleZh = titleZh
        self.titleRu = titleRu ?? titleZh
        self.score = score
        self.isCurrentUser = isCurrentUser
    }
}

public struct LocalTeamGoal: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let targetWords: Int
    public let noteZh: String

    public init(id: String, name: String, targetWords: Int, noteZh: String) {
        self.id = id
        self.name = name
        self.targetWords = targetWords
        self.noteZh = noteZh
    }
}

public struct LocalTeamTask: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String

    public init(id: String, titleZh: String, titleRu: String) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
    }
}

public enum LocalTeamTasksStore {
    public static let storageKey = "pangyi.local.team.tasks.done.v1"

    public static func defaultTasks(for teamID: String) -> [LocalTeamTask] {
        [
            LocalTeamTask(
                id: "\(teamID):collect-1",
                titleZh: "今天收藏 1 个新俄语词或句子",
                titleRu: "Добавить в избранное 1 новое слово или фразу"
            ),
            LocalTeamTask(
                id: "\(teamID):practice-1",
                titleZh: "今天完成 1 组拼写或听写练习",
                titleRu: "Пройти 1 раунд правописания или диктанта"
            ),
            LocalTeamTask(
                id: "\(teamID):read-1",
                titleZh: "今天朗读 1 段俄语例句或短文",
                titleRu: "Прослушать и прочитать 1 фрагмент текста"
            )
        ]
    }

    public static func loadCompletedIDs(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: storageKey) ?? [])
    }

    @discardableResult
    public static func toggle(taskID: String, defaults: UserDefaults = .standard) -> Set<String> {
        var set = loadCompletedIDs(defaults: defaults)
        if set.contains(taskID) {
            set.remove(taskID)
        } else {
            set.insert(taskID)
        }
        defaults.set(Array(set).sorted(), forKey: storageKey)
        return set
    }
}

public struct LocalBackupBundle: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 5

    public let schemaVersion: Int
    public let version: Int
    public let deviceOnly: Bool
    public let generatedAtISO: String
    public let items: [StudyItem]
    public let checkInDates: [String]
    public let teams: [LocalTeamGoal]
    public let grammarProgress: GrammarProgressSnapshot?
    public let wordBooksProgress: WordBooksProgressSnapshot?
    public let lookupHistory: [LookupHistoryEntry]
    // Schema 4 additions (all optional/defaulted for schema 1/2/3 compatibility)
    public let dictationMistakeIDs: [String]
    public let readingClozeProgress: [String: [String: ReadingClozeAnswer]]
    public let spellingProgress: SpellingProgressSnapshot?
    public let pronunciationRecentScores: [PronunciationScoreEntry]
    public let simultaneousHistory: [RehearsalSubtitleEntry]
    public let mixedSpeechRate: Double?
    public let dialoguePartnerLastScenarioID: String?
    // Schema 5 additions (optional/defaulted for schema 1/2/3/4 compatibility; zero media/photo/doc bytes)
    public let vocabDrillsProgress: VocabDrillsProgressSnapshot?
    public let wordGamesBestScores: WordGamesBestScores?
    public let typingRecentSpeeds: [TypingSpeedRecord]
    public let readingNotes: [ReadingNote]
    public let caseDeclensionWrongIDs: [String]
    public let verbMotionWrongIDs: [String]
    public let prepositionCaseWrongIDs: [String]
    public let speakingScenarioScores: [String: Int]
    public let completedTeamTaskIDs: [String]

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, version, deviceOnly, generatedAtISO, items, checkInDates, teams
        case grammarProgress, wordBooksProgress, lookupHistory
        case dictationMistakeIDs, readingClozeProgress, spellingProgress
        case pronunciationRecentScores, simultaneousHistory, mixedSpeechRate, dialoguePartnerLastScenarioID
        case vocabDrillsProgress, wordGamesBestScores, typingRecentSpeeds, readingNotes
        case caseDeclensionWrongIDs, verbMotionWrongIDs, prepositionCaseWrongIDs
        case speakingScenarioScores, completedTeamTaskIDs
    }

    public init(
        schemaVersion: Int = LocalBackupBundle.currentSchemaVersion,
        version: Int = 1,
        deviceOnly: Bool = true,
        generatedAtISO: String,
        items: [StudyItem],
        checkInDates: [String],
        teams: [LocalTeamGoal],
        grammarProgress: GrammarProgressSnapshot? = nil,
        wordBooksProgress: WordBooksProgressSnapshot? = nil,
        lookupHistory: [LookupHistoryEntry] = [],
        dictationMistakeIDs: [String] = [],
        readingClozeProgress: [String: [String: ReadingClozeAnswer]] = [:],
        spellingProgress: SpellingProgressSnapshot? = nil,
        pronunciationRecentScores: [PronunciationScoreEntry] = [],
        simultaneousHistory: [RehearsalSubtitleEntry] = [],
        mixedSpeechRate: Double? = nil,
        dialoguePartnerLastScenarioID: String? = nil,
        vocabDrillsProgress: VocabDrillsProgressSnapshot? = nil,
        wordGamesBestScores: WordGamesBestScores? = nil,
        typingRecentSpeeds: [TypingSpeedRecord] = [],
        readingNotes: [ReadingNote] = [],
        caseDeclensionWrongIDs: [String] = [],
        verbMotionWrongIDs: [String] = [],
        prepositionCaseWrongIDs: [String] = [],
        speakingScenarioScores: [String: Int] = [:],
        completedTeamTaskIDs: [String] = []
    ) {
        self.schemaVersion = schemaVersion
        self.version = version
        self.deviceOnly = deviceOnly
        self.generatedAtISO = generatedAtISO
        self.items = items
        self.checkInDates = checkInDates
        self.teams = teams
        self.grammarProgress = grammarProgress
        self.wordBooksProgress = wordBooksProgress
        self.lookupHistory = lookupHistory
        self.dictationMistakeIDs = dictationMistakeIDs
        self.readingClozeProgress = readingClozeProgress
        self.spellingProgress = spellingProgress
        self.pronunciationRecentScores = pronunciationRecentScores
        self.simultaneousHistory = simultaneousHistory
        self.mixedSpeechRate = mixedSpeechRate
        self.dialoguePartnerLastScenarioID = dialoguePartnerLastScenarioID
        self.vocabDrillsProgress = vocabDrillsProgress
        self.wordGamesBestScores = wordGamesBestScores
        self.typingRecentSpeeds = typingRecentSpeeds
        self.readingNotes = readingNotes
        self.caseDeclensionWrongIDs = caseDeclensionWrongIDs
        self.verbMotionWrongIDs = verbMotionWrongIDs
        self.prepositionCaseWrongIDs = prepositionCaseWrongIDs
        self.speakingScenarioScores = speakingScenarioScores
        self.completedTeamTaskIDs = completedTeamTaskIDs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.deviceOnly = try c.decodeIfPresent(Bool.self, forKey: .deviceOnly) ?? true
        self.generatedAtISO = try c.decodeIfPresent(String.self, forKey: .generatedAtISO) ?? ""
        self.items = try c.decodeIfPresent([StudyItem].self, forKey: .items) ?? []
        self.checkInDates = try c.decodeIfPresent([String].self, forKey: .checkInDates) ?? []
        self.teams = try c.decodeIfPresent([LocalTeamGoal].self, forKey: .teams) ?? []
        self.grammarProgress = try c.decodeIfPresent(GrammarProgressSnapshot.self, forKey: .grammarProgress)
        self.wordBooksProgress = try c.decodeIfPresent(WordBooksProgressSnapshot.self, forKey: .wordBooksProgress)
        self.lookupHistory = try c.decodeIfPresent([LookupHistoryEntry].self, forKey: .lookupHistory) ?? []
        self.dictationMistakeIDs = try c.decodeIfPresent([String].self, forKey: .dictationMistakeIDs) ?? []
        self.readingClozeProgress = try c.decodeIfPresent([String: [String: ReadingClozeAnswer]].self, forKey: .readingClozeProgress) ?? [:]
        self.spellingProgress = try c.decodeIfPresent(SpellingProgressSnapshot.self, forKey: .spellingProgress)
        self.pronunciationRecentScores = try c.decodeIfPresent([PronunciationScoreEntry].self, forKey: .pronunciationRecentScores) ?? []
        self.simultaneousHistory = try c.decodeIfPresent([RehearsalSubtitleEntry].self, forKey: .simultaneousHistory) ?? []
        self.mixedSpeechRate = try c.decodeIfPresent(Double.self, forKey: .mixedSpeechRate)
        self.dialoguePartnerLastScenarioID = try c.decodeIfPresent(String.self, forKey: .dialoguePartnerLastScenarioID)
        self.vocabDrillsProgress = try c.decodeIfPresent(VocabDrillsProgressSnapshot.self, forKey: .vocabDrillsProgress)
        self.wordGamesBestScores = try c.decodeIfPresent(WordGamesBestScores.self, forKey: .wordGamesBestScores)
        self.typingRecentSpeeds = try c.decodeIfPresent([TypingSpeedRecord].self, forKey: .typingRecentSpeeds) ?? []
        self.readingNotes = try c.decodeIfPresent([ReadingNote].self, forKey: .readingNotes) ?? []
        self.caseDeclensionWrongIDs = try c.decodeIfPresent([String].self, forKey: .caseDeclensionWrongIDs) ?? []
        self.verbMotionWrongIDs = try c.decodeIfPresent([String].self, forKey: .verbMotionWrongIDs) ?? []
        self.prepositionCaseWrongIDs = try c.decodeIfPresent([String].self, forKey: .prepositionCaseWrongIDs) ?? []
        self.speakingScenarioScores = try c.decodeIfPresent([String: Int].self, forKey: .speakingScenarioScores) ?? [:]
        self.completedTeamTaskIDs = try c.decodeIfPresent([String].self, forKey: .completedTeamTaskIDs) ?? []
    }

    public static func make(
        items: [StudyItem],
        checkInDates: [String],
        teams: [LocalTeamGoal],
        grammarProgress: GrammarProgressSnapshot? = nil,
        wordBooksProgress: WordBooksProgressSnapshot? = nil,
        lookupHistory: [LookupHistoryEntry] = [],
        dictationMistakeIDs: [String] = [],
        readingClozeProgress: [String: [String: ReadingClozeAnswer]] = [:],
        spellingProgress: SpellingProgressSnapshot? = nil,
        pronunciationRecentScores: [PronunciationScoreEntry] = [],
        simultaneousHistory: [RehearsalSubtitleEntry] = [],
        mixedSpeechRate: Double? = nil,
        dialoguePartnerLastScenarioID: String? = nil,
        vocabDrillsProgress: VocabDrillsProgressSnapshot? = nil,
        wordGamesBestScores: WordGamesBestScores? = nil,
        typingRecentSpeeds: [TypingSpeedRecord] = [],
        readingNotes: [ReadingNote] = [],
        caseDeclensionWrongIDs: [String] = [],
        verbMotionWrongIDs: [String] = [],
        prepositionCaseWrongIDs: [String] = [],
        speakingScenarioScores: [String: Int] = [:],
        completedTeamTaskIDs: [String] = [],
        now: Date = Date()
    ) -> LocalBackupBundle {
        LocalBackupBundle(
            schemaVersion: currentSchemaVersion,
            version: 1,
            deviceOnly: true,
            generatedAtISO: ISO8601DateFormatter().string(from: now),
            items: items,
            checkInDates: Array(Set(checkInDates)).sorted(),
            teams: teams,
            grammarProgress: grammarProgress,
            wordBooksProgress: wordBooksProgress,
            lookupHistory: lookupHistory,
            dictationMistakeIDs: dictationMistakeIDs,
            readingClozeProgress: readingClozeProgress,
            spellingProgress: spellingProgress,
            pronunciationRecentScores: pronunciationRecentScores,
            simultaneousHistory: simultaneousHistory,
            mixedSpeechRate: mixedSpeechRate,
            dialoguePartnerLastScenarioID: dialoguePartnerLastScenarioID,
            vocabDrillsProgress: vocabDrillsProgress,
            wordGamesBestScores: wordGamesBestScores,
            typingRecentSpeeds: typingRecentSpeeds,
            readingNotes: readingNotes,
            caseDeclensionWrongIDs: caseDeclensionWrongIDs,
            verbMotionWrongIDs: verbMotionWrongIDs,
            prepositionCaseWrongIDs: prepositionCaseWrongIDs,
            speakingScenarioScores: speakingScenarioScores,
            completedTeamTaskIDs: completedTeamTaskIDs
        )
    }

    public static func exportCurrent(
        items: [StudyItem],
        defaults: UserDefaults = .standard,
        now: Date = Date()
    ) -> LocalBackupBundle {
        let grammar = GrammarCourseProgressState.load(from: defaults)
        let grammarSnap = GrammarProgressSnapshot(
            progressByLessonID: grammar.progressByLessonID,
            lastVisitedLessonID: grammar.lastVisitedLessonID
        )
        let wb = WordBooksMemoryState.load(from: defaults)
        let wbSnap = WordBooksProgressSnapshot(
            shelfBookIDs: wb.shelfBookIDs,
            activeBookID: wb.activeBookID,
            preferredRoundSize: wb.preferredRoundSize,
            progressByBookID: wb.progressByBookID
        )
        let mixedRate: Double? = defaults.object(forKey: MixedSpeechSpeedStore.storageKey) != nil
            ? MixedSpeechSpeedStore.loadRate(defaults: defaults)
            : nil
        return LocalBackupBundle.make(
            items: items,
            checkInDates: StudyRecordsEngine.loadCheckInDates(defaults: defaults),
            teams: LocalCommunityEngine.loadLocalTeams(defaults: defaults),
            grammarProgress: grammarSnap,
            wordBooksProgress: wbSnap,
            lookupHistory: LookupHistoryStore.load(defaults: defaults),
            dictationMistakeIDs: DictationMistakesStore.load(defaults: defaults),
            readingClozeProgress: ReadingClozeProgressStore.loadAll(defaults: defaults),
            spellingProgress: SpellingProgressStore.load(defaults: defaults),
            pronunciationRecentScores: PronunciationRecentScoresStore.load(defaults: defaults),
            simultaneousHistory: SimultaneousHistoryStore.load(defaults: defaults),
            mixedSpeechRate: mixedRate,
            dialoguePartnerLastScenarioID: DialoguePartnerScenarioStore.loadLastScenarioID(defaults: defaults),
            vocabDrillsProgress: VocabDrillsProgressStore.load(defaults: defaults),
            wordGamesBestScores: WordGamesBestStore.load(defaults: defaults),
            typingRecentSpeeds: TypingRecentSpeedsStore.load(defaults: defaults),
            readingNotes: ReadingNotesStore.loadReadingNotes(defaults: defaults),
            caseDeclensionWrongIDs: CaseDeclensionWrongStore.load(defaults: defaults),
            verbMotionWrongIDs: VerbMotionWrongStore.load(defaults: defaults),
            prepositionCaseWrongIDs: PrepositionCaseWrongStore.load(defaults: defaults),
            speakingScenarioScores: SpeakingScenarioScoreStore.loadAll(defaults: defaults),
            completedTeamTaskIDs: Array(LocalTeamTasksStore.loadCompletedIDs(defaults: defaults)).sorted(),
            now: now
        )
    }

    public func encodedJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(self),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    public static let maxBackupBytes = 2_097_152
    public static let maxBackupEntries = 5_000

    public static func decode(from data: Data) throws -> LocalBackupBundle {
        try decodeValidated(from: data)
    }

    public static func decodeValidated(
        from data: Data,
        maxBytes: Int = LocalBackupBundle.maxBackupBytes,
        maxItems: Int = LocalBackupBundle.maxBackupEntries
    ) throws -> LocalBackupBundle {
        guard data.count <= maxBytes else {
            throw LocalBackupValidationError.fileTooLarge(data.count)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let bundle = try decoder.decode(LocalBackupBundle.self, from: data)
        guard bundle.version == 1 else {
            throw LocalBackupValidationError.unsupportedVersion(bundle.version)
        }
        guard (1...LocalBackupBundle.currentSchemaVersion).contains(bundle.schemaVersion) else {
            throw LocalBackupValidationError.unsupportedSchemaVersion(bundle.schemaVersion)
        }
        guard bundle.items.count <= maxItems else {
            throw LocalBackupValidationError.tooManyItems("items")
        }
        guard bundle.checkInDates.count <= 3_660 else {
            throw LocalBackupValidationError.tooManyItems("checkInDates")
        }
        guard bundle.lookupHistory.count <= maxItems else {
            throw LocalBackupValidationError.tooManyItems("lookupHistory")
        }
        guard bundle.readingNotes.count <= maxItems else {
            throw LocalBackupValidationError.tooManyItems("readingNotes")
        }
        if !bundle.generatedAtISO.isEmpty {
            let iso = ISO8601DateFormatter()
            if iso.date(from: bundle.generatedAtISO) == nil {
                throw LocalBackupValidationError.invalidDate(bundle.generatedAtISO)
            }
        }
        var seenIDs = Set<String>()
        for item in bundle.items {
            let trimmedID = item.id.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedRu = item.russianText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedID.isEmpty, !trimmedRu.isEmpty else {
                throw LocalBackupValidationError.invalidField("StudyItem")
            }
            guard seenIDs.insert(trimmedID).inserted else {
                throw LocalBackupValidationError.duplicateItemID(trimmedID)
            }
        }
        for dateStr in bundle.checkInDates {
            guard isValidDateString(dateStr) else {
                throw LocalBackupValidationError.invalidDate(dateStr)
            }
        }
        if let scores = bundle.wordGamesBestScores {
            guard (scores.bestScrambleSeconds ?? 0) >= 0,
                  (scores.bestTimedScore ?? 0) >= 0,
                  (scores.bestSpotErrorScore ?? 0) >= 0 else {
                throw LocalBackupValidationError.invalidField("wordGamesBestScores")
            }
        }
        for speed in bundle.typingRecentSpeeds {
            guard speed.cpm >= 0 else {
                throw LocalBackupValidationError.invalidField("typingRecentSpeeds")
            }
        }
        for (_, score) in bundle.speakingScenarioScores {
            guard score >= 0 else {
                throw LocalBackupValidationError.invalidField("speakingScenarioScores")
            }
        }
        return bundle
    }

    private static func isValidDateString(_ value: String) -> Bool {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (2000...2100).contains(y), (1...12).contains(m), (1...31).contains(d) else {
            return false
        }
        return true
    }
}

public enum LocalBackupValidationError: Error, Equatable, Sendable {
    case fileTooLarge(Int)
    case unsupportedVersion(Int)
    case unsupportedSchemaVersion(Int)
    case tooManyItems(String)
    case duplicateItemID(String)
    case invalidDate(String)
    case invalidField(String)
}

public struct LocalBackupImportPreview: Equatable, Sendable {
    public let schemaVersion: Int
    public let newItemsCount: Int
    public let existingItemsCount: Int
    public let newCheckInDaysCount: Int
    public let newNotesCount: Int
    public let bundle: LocalBackupBundle

    public init(
        schemaVersion: Int,
        newItemsCount: Int,
        existingItemsCount: Int,
        newCheckInDaysCount: Int,
        newNotesCount: Int,
        bundle: LocalBackupBundle
    ) {
        self.schemaVersion = schemaVersion
        self.newItemsCount = newItemsCount
        self.existingItemsCount = existingItemsCount
        self.newCheckInDaysCount = newCheckInDaysCount
        self.newNotesCount = newNotesCount
        self.bundle = bundle
    }
}

public enum LocalCommunityEngine {
    public static let offlineNoticeZh = "未连接服务器，数据不出这台手机。本页仅为本机演示，不含账号、登录、云端上传或邀请链接。"
    public static let offlineNoticeRu = "Сервер не подключён, данные не покидают это устройство. Локальная демонстрация без аккаунтов и загрузки."
    public static let teamsKey = "pangyi.local.demo.teams"

    public static func buildLocalRanking(items: [StudyItem], checkInDates: [String]) -> [LocalRankingMilestone] {
        let userScore = items.count * 10 + Set(checkInDates).count * 20
        let raw: [(String, String, String, Int, Bool)] = [
            ("self", "本机学习者（当前设备）", "Мой прогресс (это устройство)", userScore, true),
            ("tier-1", "旁译原创示例 · 入门目标档（A1）", "Ориентир Pangyi · Базовый (A1)", 100, false),
            ("tier-2", "旁译原创示例 · 进阶目标档（A2）", "Ориентир Pangyi · Средний (A2)", 250, false),
            ("tier-3", "旁译原创示例 · 熟练目标档（B1）", "Ориентир Pangyi · Продвинутый (B1)", 500, false)
        ]
        let sorted = raw.sorted { $0.3 > $1.3 }
        return sorted.enumerated().map { idx, row in
            LocalRankingMilestone(
                id: row.0,
                rankLabel: "#\(idx + 1)",
                titleZh: row.1,
                titleRu: row.2,
                score: row.3,
                isCurrentUser: row.4
            )
        }
    }

    public static func loadLocalTeams(defaults: UserDefaults = .standard) -> [LocalTeamGoal] {
        guard let data = defaults.data(forKey: teamsKey),
              let decoded = try? JSONDecoder().decode([LocalTeamGoal].self, from: data),
              !decoded.isEmpty else {
            return [
                LocalTeamGoal(id: "local-team-a1", name: "本机自习小组（示例）", targetWords: 60, noteZh: "仅保存在本机，用于个人阶段目标演练。")
            ]
        }
        return decoded
    }

    public static func saveLocalTeams(_ teams: [LocalTeamGoal], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(teams) {
            defaults.set(data, forKey: teamsKey)
        }
    }

    public static func previewBackup(
        _ bundle: LocalBackupBundle,
        against repository: StudyRepository,
        defaults: UserDefaults = .standard
    ) -> LocalBackupImportPreview {
        let existingIDs = Set(repository.allItems().map(\.id))
        let newItems = bundle.items.filter { !existingIDs.contains($0.id) }.count
        let existingItems = bundle.items.count - newItems

        let localDates = Set(StudyRecordsEngine.loadCheckInDates(defaults: defaults))
        let newDates = Set(bundle.checkInDates).subtracting(localDates).count

        let localNoteIDs = Set(ReadingNotesStore.loadReadingNotes(defaults: defaults).map(\.id))
        let newNotes = bundle.readingNotes.filter { !localNoteIDs.contains($0.id) }.count

        return LocalBackupImportPreview(
            schemaVersion: bundle.schemaVersion,
            newItemsCount: newItems,
            existingItemsCount: existingItems,
            newCheckInDaysCount: newDates,
            newNotesCount: newNotes,
            bundle: bundle
        )
    }

    public static func mergeCheckInDateSets(local: [String], incoming: [String]) -> [String] {
        Array(Set(local).union(incoming)).sorted()
    }

    @discardableResult
    public static func mergeCheckInDates(_ incoming: [String], defaults: UserDefaults = .standard) -> [String] {
        let existing = StudyRecordsEngine.loadCheckInDates(defaults: defaults)
        let merged = mergeCheckInDateSets(local: existing, incoming: incoming)
        defaults.set(merged, forKey: StudyRecordsEngine.checkInDatesKey)
        return merged
    }

    public static func restoreBackup(
        _ bundle: LocalBackupBundle,
        into store: StudyRepository,
        defaults: UserDefaults = .standard
    ) {
        for item in bundle.items {
            store.upsertFavorite(item)
        }
        _ = mergeCheckInDates(bundle.checkInDates, defaults: defaults)

        if !bundle.teams.isEmpty {
            var existingTeams = loadLocalTeams(defaults: defaults)
            for t in bundle.teams where !existingTeams.contains(where: { $0.id == t.id }) {
                existingTeams.append(t)
            }
            saveLocalTeams(existingTeams, defaults: defaults)
        }

        if let incomingGrammar = bundle.grammarProgress {
            let current = GrammarCourseProgressState.load(from: defaults)
            var mergedProgress = current.progressByLessonID
            for (k, v) in incomingGrammar.progressByLessonID {
                mergedProgress[k] = v
            }
            let mergedSnap = GrammarProgressSnapshot(
                progressByLessonID: mergedProgress,
                lastVisitedLessonID: incomingGrammar.lastVisitedLessonID ?? current.lastVisitedLessonID
            )
            if let data = try? JSONEncoder().encode(mergedSnap) {
                defaults.set(data, forKey: GrammarCourseProgressState.storageKey)
            }
        }

        if let incomingWB = bundle.wordBooksProgress {
            let current = WordBooksMemoryState.load(from: defaults)
            var mergedBooks = current.progressByBookID
            for (k, v) in incomingWB.progressByBookID {
                mergedBooks[k] = v
            }
            var shelf = current.shelfBookIDs
            for id in incomingWB.shelfBookIDs where !shelf.contains(id) {
                shelf.append(id)
            }
            let mergedSnap = WordBooksProgressSnapshot(
                shelfBookIDs: shelf,
                activeBookID: incomingWB.activeBookID ?? current.activeBookID,
                preferredRoundSize: incomingWB.preferredRoundSize,
                progressByBookID: mergedBooks
            )
            if let data = try? JSONEncoder().encode(mergedSnap) {
                defaults.set(data, forKey: WordBooksMemoryState.storageKey)
            }
        }

        if !bundle.lookupHistory.isEmpty {
            for entry in bundle.lookupHistory.reversed() {
                LookupHistoryStore.record(
                    lemma: entry.lemma,
                    chineseMeaning: entry.chineseMeaning,
                    at: entry.lookedUpAt,
                    defaults: defaults
                )
            }
        }

        // Schema 4 merge-by-ID imports (never overwrite whole local tables)
        if !bundle.dictationMistakeIDs.isEmpty {
            for mistakeID in bundle.dictationMistakeIDs {
                _ = DictationMistakesStore.recordWrong(itemID: mistakeID, defaults: defaults)
            }
        }

        if !bundle.readingClozeProgress.isEmpty {
            var mergedCloze = ReadingClozeProgressStore.loadAll(defaults: defaults)
            for (articleID, incomingMap) in bundle.readingClozeProgress {
                var articleMap = mergedCloze[articleID] ?? [:]
                for (clozeID, ans) in incomingMap {
                    articleMap[clozeID] = ans
                }
                mergedCloze[articleID] = articleMap
            }
            if let data = try? JSONEncoder().encode(mergedCloze) {
                defaults.set(data, forKey: ReadingClozeProgressStore.storageKey)
            }
        }

        if let incomingSpelling = bundle.spellingProgress {
            var current = SpellingProgressStore.load(defaults: defaults)
            if current.lastBookID == nil, let incomingLast = incomingSpelling.lastBookID {
                current.lastBookID = incomingLast
            }
            for (bookID, ids) in incomingSpelling.answeredWordIDsByBookID {
                var existing = current.answeredWordIDsByBookID[bookID] ?? []
                for wid in ids where !existing.contains(wid) {
                    existing.append(wid)
                }
                current.answeredWordIDsByBookID[bookID] = existing
            }
            SpellingProgressStore.save(current, defaults: defaults)
        }

        if !bundle.pronunciationRecentScores.isEmpty {
            var byID: [UUID: PronunciationScoreEntry] = [:]
            for e in PronunciationRecentScoresStore.load(defaults: defaults) {
                byID[e.id] = e
            }
            for e in bundle.pronunciationRecentScores where byID[e.id] == nil {
                byID[e.id] = e
            }
            let merged = Array(byID.values.sorted { $0.recordedAt > $1.recordedAt }.prefix(PronunciationRecentScoresStore.maxCount))
            if let data = try? JSONEncoder().encode(merged) {
                defaults.set(data, forKey: PronunciationRecentScoresStore.storageKey)
            }
        }

        if !bundle.simultaneousHistory.isEmpty {
            var byID: [UUID: RehearsalSubtitleEntry] = [:]
            for e in SimultaneousHistoryStore.load(defaults: defaults) {
                byID[e.id] = e
            }
            for e in bundle.simultaneousHistory where byID[e.id] == nil {
                byID[e.id] = e
            }
            let merged = Array(byID.values.sorted { $0.confirmedAt > $1.confirmedAt }.prefix(SimultaneousHistoryStore.maxCount))
            if let data = try? JSONEncoder().encode(merged) {
                defaults.set(data, forKey: SimultaneousHistoryStore.storageKey)
            }
        }

        if let rate = bundle.mixedSpeechRate {
            MixedSpeechSpeedStore.saveRate(rate, defaults: defaults)
        }

        if let scenarioID = bundle.dialoguePartnerLastScenarioID, !scenarioID.isEmpty {
            DialoguePartnerScenarioStore.saveLastScenarioID(scenarioID, defaults: defaults)
        }

        // Schema 5 merge-by-ID imports (never overwrite whole tables)
        if let incomingDrills = bundle.vocabDrillsProgress {
            var current = VocabDrillsProgressStore.load(defaults: defaults)
            if current.lastModeRaw == nil {
                current.lastModeRaw = incomingDrills.lastModeRaw
            }
            for wid in incomingDrills.wrongWordIDs where !current.wrongWordIDs.contains(wid) {
                current.wrongWordIDs.append(wid)
            }
            VocabDrillsProgressStore.save(current, defaults: defaults)
        }

        if let incomingBest = bundle.wordGamesBestScores {
            if let s = incomingBest.bestScrambleSeconds {
                _ = WordGamesBestStore.recordScramble(seconds: s, defaults: defaults)
            }
            if let t = incomingBest.bestTimedScore {
                _ = WordGamesBestStore.recordTimed(score: t, defaults: defaults)
            }
            if let sp = incomingBest.bestSpotErrorScore {
                _ = WordGamesBestStore.recordSpotError(score: sp, defaults: defaults)
            }
        }

        if !bundle.typingRecentSpeeds.isEmpty {
            var byID: [String: TypingSpeedRecord] = [:]
            for r in TypingRecentSpeedsStore.load(defaults: defaults) { byID[r.id] = r }
            for r in bundle.typingRecentSpeeds where byID[r.id] == nil { byID[r.id] = r }
            let merged = Array(byID.values.sorted { $0.recordedAt > $1.recordedAt }.prefix(TypingRecentSpeedsStore.maxCount))
            if let data = try? JSONEncoder().encode(merged) {
                defaults.set(data, forKey: TypingRecentSpeedsStore.storageKey)
            }
        }

        if !bundle.readingNotes.isEmpty {
            var existing = ReadingNotesStore.loadReadingNotes(defaults: defaults)
            let existingIDs = Set(existing.map(\.id))
            for note in bundle.readingNotes where !existingIDs.contains(note.id) {
                existing.append(note)
            }
            ReadingNotesStore.saveReadingNotes(existing, defaults: defaults)
        }

        for qid in bundle.caseDeclensionWrongIDs {
            _ = CaseDeclensionWrongStore.recordWrong(questionID: qid, defaults: defaults)
        }
        for qid in bundle.verbMotionWrongIDs {
            _ = VerbMotionWrongStore.recordWrong(questionID: qid, defaults: defaults)
        }
        for qid in bundle.prepositionCaseWrongIDs {
            _ = PrepositionCaseWrongStore.recordWrong(questionID: qid, defaults: defaults)
        }

        if !bundle.speakingScenarioScores.isEmpty {
            let existing = SpeakingScenarioScoreStore.loadAll(defaults: defaults)
            for (sid, sc) in bundle.speakingScenarioScores {
                let mergedScore = max(existing[sid] ?? 0, sc)
                SpeakingScenarioScoreStore.save(score: mergedScore, for: sid, defaults: defaults)
            }
        }

        if !bundle.completedTeamTaskIDs.isEmpty {
            let merged = LocalTeamTasksStore.loadCompletedIDs(defaults: defaults).union(bundle.completedTeamTaskIDs)
            defaults.set(Array(merged).sorted(), forKey: LocalTeamTasksStore.storageKey)
        }
    }
}
