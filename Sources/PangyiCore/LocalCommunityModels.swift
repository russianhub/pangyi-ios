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
    public let score: Int
    public let isCurrentUser: Bool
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


public struct LocalBackupBundle: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 3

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

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, version, deviceOnly, generatedAtISO, items, checkInDates, teams
        case grammarProgress, wordBooksProgress, lookupHistory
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
        lookupHistory: [LookupHistoryEntry] = []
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
    }

    public static func make(
        items: [StudyItem],
        checkInDates: [String],
        teams: [LocalTeamGoal],
        grammarProgress: GrammarProgressSnapshot? = nil,
        wordBooksProgress: WordBooksProgressSnapshot? = nil,
        lookupHistory: [LookupHistoryEntry] = [],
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
            lookupHistory: lookupHistory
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

    public static func decode(from data: Data) throws -> LocalBackupBundle {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let bundle = try decoder.decode(LocalBackupBundle.self, from: data)
        guard bundle.version == 1 else { throw ServiceError.invalidResponse }
        return bundle
    }
}

public enum LocalCommunityEngine {
    public static let offlineNoticeZh = "未连接服务器，数据不出这台手机。本页仅为本机演示，不含账号、登录、云端上传或邀请链接。"
    public static let offlineNoticeRu = "Сервер не подключён, данные не покидают это устройство. Локальная демонстрация без аккаунтов и загрузки."
    public static let teamsKey = "pangyi.local.demo.teams"

    public static func buildLocalRanking(items: [StudyItem], checkInDates: [String]) -> [LocalRankingMilestone] {
        let userScore = items.count * 10 + Set(checkInDates).count * 20
        let raw: [(String, String, Int, Bool)] = [
            ("self", "本机学习者（当前设备）", userScore, true),
            ("tier-1", "旁译原创示例 · 入门目标档（A1）", 100, false),
            ("tier-2", "旁译原创示例 · 进阶目标档（A2）", 250, false),
            ("tier-3", "旁译原创示例 · 熟练目标档（B1）", 500, false)
        ]
        let sorted = raw.sorted { $0.2 > $1.2 }
        return sorted.enumerated().map { idx, row in
            LocalRankingMilestone(
                id: row.0,
                rankLabel: "#\(idx + 1)",
                titleZh: row.1,
                score: row.2,
                isCurrentUser: row.3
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
    }
}
