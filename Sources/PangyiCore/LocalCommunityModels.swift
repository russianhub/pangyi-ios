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
    public let version: Int
    public let deviceOnly: Bool
    public let generatedAtISO: String
    public let items: [StudyItem]
    public let checkInDates: [String]
    public let teams: [LocalTeamGoal]

    public init(
        version: Int = 1,
        deviceOnly: Bool = true,
        generatedAtISO: String,
        items: [StudyItem],
        checkInDates: [String],
        teams: [LocalTeamGoal]
    ) {
        self.version = version
        self.deviceOnly = deviceOnly
        self.generatedAtISO = generatedAtISO
        self.items = items
        self.checkInDates = checkInDates
        self.teams = teams
    }

    public static func make(
        items: [StudyItem],
        checkInDates: [String],
        teams: [LocalTeamGoal],
        now: Date = Date()
    ) -> LocalBackupBundle {
        LocalBackupBundle(
            version: 1,
            deviceOnly: true,
            generatedAtISO: ISO8601DateFormatter().string(from: now),
            items: items,
            checkInDates: Array(Set(checkInDates)).sorted(),
            teams: teams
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

    @discardableResult
    public static func mergeCheckInDates(_ incoming: [String], defaults: UserDefaults = .standard) -> [String] {
        let existing = StudyRecordsEngine.loadCheckInDates(defaults: defaults)
        let merged = Array(Set(existing).union(incoming)).sorted()
        defaults.set(merged, forKey: StudyRecordsEngine.checkInDatesKey)
        return merged
    }
}
