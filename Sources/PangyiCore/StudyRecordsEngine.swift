import Foundation

public struct StudyStatisticsSummary: Equatable, Sendable {
    public let totalSaved: Int
    public let wordCount: Int
    public let sentenceCount: Int
    public let dueCount: Int
    public let masteredCount: Int
    public let totalReviews: Int
    public let checkInDays: Int
    public let currentStreak: Int

    public init(
        totalSaved: Int,
        wordCount: Int,
        sentenceCount: Int,
        dueCount: Int,
        masteredCount: Int,
        totalReviews: Int,
        checkInDays: Int,
        currentStreak: Int
    ) {
        self.totalSaved = totalSaved
        self.wordCount = wordCount
        self.sentenceCount = sentenceCount
        self.dueCount = dueCount
        self.masteredCount = masteredCount
        self.totalReviews = totalReviews
        self.checkInDays = checkInDays
        self.currentStreak = currentStreak
    }
}

public struct StudyRewardTask: Equatable, Identifiable, Sendable {
    public let id: String
    public let titleZh: String
    public let descriptionZh: String
    public let current: Int
    public let target: Int
    public var isCompleted: Bool { current >= target }
}

public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public let savedCount: Int
    public let dueCount: Int
    public let streakDays: Int
    public let checkedInToday: Bool
    public let updatedAtISO: String

    public init(savedCount: Int, dueCount: Int, streakDays: Int, checkedInToday: Bool, updatedAtISO: String) {
        self.savedCount = savedCount
        self.dueCount = dueCount
        self.streakDays = streakDays
        self.checkedInToday = checkedInToday
        self.updatedAtISO = updatedAtISO
    }

    public func encodedJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}

public enum StudyRecordsEngine {
    public static let checkInDatesKey = "pangyi.local.checkin.dates"
    public static let widgetSnapshotKey = "pangyi.local.widget.snapshot"

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 1970
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func loadCheckInDates(defaults: UserDefaults = .standard) -> [String] {
        let arr = defaults.stringArray(forKey: checkInDatesKey) ?? []
        return Array(Set(arr)).sorted()
    }

    @discardableResult
    public static func recordCheckIn(date: Date = Date(), defaults: UserDefaults = .standard, calendar: Calendar = .current) -> [String] {
        var dates = Set(defaults.stringArray(forKey: checkInDatesKey) ?? [])
        dates.insert(dayKey(for: date, calendar: calendar))
        let sorted = Array(dates).sorted()
        defaults.set(sorted, forKey: checkInDatesKey)
        return sorted
    }

    public static func currentStreak(dates: [String], today: Date = Date(), calendar: Calendar = .current) -> Int {
        let set = Set(dates)
        guard !set.isEmpty else { return 0 }
        var streak = 0
        var cursor = today
        let todayStr = dayKey(for: today, calendar: calendar)
        if !set.contains(todayStr), let yesterday = calendar.date(byAdding: .day, value: -1, to: today) {
            cursor = yesterday
        }
        while set.contains(dayKey(for: cursor, calendar: calendar)) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    public static func computeStatistics(
        items: [StudyItem],
        dueItems: [StudyItem],
        checkInDates: [String],
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> StudyStatisticsSummary {
        let words = items.filter { $0.kind == .word }.count
        let sentences = items.filter { $0.kind == .sentence }.count
        let mastered = items.filter { $0.reviewState.streak >= 3 }.count
        let totalReviews = items.reduce(into: 0) { partial, item in
            partial += item.reviewState.streak
        }
        let streak = currentStreak(dates: checkInDates, today: today, calendar: calendar)
        return StudyStatisticsSummary(
            totalSaved: items.count,
            wordCount: words,
            sentenceCount: sentences,
            dueCount: dueItems.count,
            masteredCount: mastered,
            totalReviews: totalReviews,
            checkInDays: Set(checkInDates).count,
            currentStreak: streak
        )
    }

    public static func computeRewards(summary: StudyStatisticsSummary, checkedInToday: Bool) -> [StudyRewardTask] {
        [
            StudyRewardTask(
                id: "reward-checkin-today",
                titleZh: "完成今日学习打卡",
                descriptionZh: "在本机记录一次今日打卡，保持学习节奏。",
                current: checkedInToday ? 1 : 0,
                target: 1
            ),
            StudyRewardTask(
                id: "reward-save-5",
                titleZh: "积累 5 条本机收藏",
                descriptionZh: "通过词典、阅读或听读收藏至少 5 个词条或例句。",
                current: min(summary.totalSaved, 5),
                target: 5
            ),
            StudyRewardTask(
                id: "reward-streak-3",
                titleZh: "连续打卡 3 天",
                descriptionZh: "基于本机打卡日期计算连续天数。",
                current: min(summary.currentStreak, 3),
                target: 3
            ),
            StudyRewardTask(
                id: "reward-master-3",
                titleZh: "熟练掌握 3 个词条",
                descriptionZh: "在复习中累计完成至少 3 次复习的词条达到 3 个。",
                current: min(summary.masteredCount, 3),
                target: 3
            ),
            StudyRewardTask(
                id: "reward-save-25",
                titleZh: "积累 25 条本机收藏",
                descriptionZh: "持续从阅读、同根词与查词中收藏 25 个常用表达。",
                current: min(summary.totalSaved, 25),
                target: 25
            ),
            StudyRewardTask(
                id: "reward-streak-7",
                titleZh: "连续打卡 7 天",
                descriptionZh: "保持一周不间断的俄语学习节奏。",
                current: min(summary.currentStreak, 7),
                target: 7
            ),
            StudyRewardTask(
                id: "reward-reviews-20",
                titleZh: "累计复习 20 次",
                descriptionZh: "在今日复习中累计完成 20 次词卡回忆。",
                current: min(summary.totalReviews, 20),
                target: 20
            )
        ]
    }

    @discardableResult
    public static func exportWidgetSnapshot(
        summary: StudyStatisticsSummary,
        checkedInToday: Bool,
        now: Date = Date(),
        defaults: UserDefaults = .standard
    ) -> WidgetSnapshot {
        let formatter = ISO8601DateFormatter()
        let snapshot = WidgetSnapshot(
            savedCount: summary.totalSaved,
            dueCount: summary.dueCount,
            streakDays: summary.currentStreak,
            checkedInToday: checkedInToday,
            updatedAtISO: formatter.string(from: now)
        )
        defaults.set(snapshot.encodedJSON(), forKey: widgetSnapshotKey)
        return snapshot
    }
}
