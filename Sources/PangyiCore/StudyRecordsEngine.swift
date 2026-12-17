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
            ),
            StudyRewardTask(
                id: "reward-save-50",
                titleZh: "收藏突破 50 条",
                descriptionZh: "在本机积累 50 条俄语单词或地道例句。",
                current: min(summary.totalSaved, 50),
                target: 50
            ),
            StudyRewardTask(
                id: "reward-streak-14",
                titleZh: "连续打卡 14 天",
                descriptionZh: "坚持两周每日在本机完成俄语学习打卡。",
                current: min(summary.currentStreak, 14),
                target: 14
            ),
            StudyRewardTask(
                id: "reward-reviews-50",
                titleZh: "累计复习 50 次",
                descriptionZh: "在本机间隔复习中累计完成 50 次词卡回忆。",
                current: min(summary.totalReviews, 50),
                target: 50
            ),
            StudyRewardTask(
                id: "reward-master-10",
                titleZh: "熟练掌握 10 个词条",
                descriptionZh: "复习次数达到 3 次以上的熟练词条达到 10 个。",
                current: min(summary.masteredCount, 10),
                target: 10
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

    public static let widgetThemeKey = "pangyi.widget.theme.v1"
    public static let dailyActivityKey = "pangyi.records.dailyActivity.v1"

    public static func loadWidgetTheme(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: widgetThemeKey) ?? "ocean"
    }

    public static func saveWidgetTheme(_ theme: String, defaults: UserDefaults = .standard) {
        defaults.set(theme, forKey: widgetThemeKey)
    }

    public static let dailySentences: [(ru: String, zh: String)] = [
        ("Ка\u{0301}ждый де\u{0301}нь — ма\u{0301}ленький шаг к свобо\u{0301}дной ре\u{0301}чи.", "每一天都是迈向流利表达的一小步。"),
        ("Повторе\u{0301}ние — мать уче\u{0301}ния.", "温故而知新，复习是学习之母。"),
        ("Слу\u{0301}шай внима\u{0301}тельно и говори\u{0301} сме\u{0301}ло.", "仔细倾听，大胆开口说俄语。"),
        ("Но\u{0301}вое сло\u{0301}во в приме\u{0301}ре запомина\u{0301}ется быстре\u{0301}е.", "把生词放进例句里记得更快。"),
        ("Терпе\u{0301}ние и труд всё перетру\u{0301}т.", "只要有恒心，铁杵磨成针。"),
        ("Чте\u{0301}ние вслух помога\u{0301}ет почу\u{0301}вствовать ритм ударе\u{0301}ния.", "大声朗读有助于体会俄语重音的节奏。"),
        ("Пять мину\u{0301}т ка\u{0301}ждый ве\u{0301}чер лу\u{0301}чше ре\u{0301}дкого марафо\u{0301}на.", "每晚坚持五分钟，胜过偶尔长时间突击。")
    ]

    public static func dailySentence(for date: Date = Date(), calendar: Calendar = Calendar(identifier: .gregorian)) -> (ru: String, zh: String) {
        let ordinal = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        return dailySentences[(ordinal - 1) % dailySentences.count]
    }

    public static func loadDailyStudyActivity(defaults: UserDefaults = .standard) -> [String: Int] {
        guard let raw = defaults.object(forKey: dailyActivityKey) as? [String: Any] else { return [:] }
        var map: [String: Int] = [:]
        for (key, value) in raw {
            if let number = value as? Int {
                map[key] = number
            } else if let number = value as? NSNumber {
                map[key] = number.intValue
            }
        }
        return map
    }

    @discardableResult
    public static func recordDailyStudyActivity(
        count: Int = 1,
        date: Date = Date(),
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current
    ) -> [String: Int] {
        guard count > 0 else { return loadDailyStudyActivity(defaults: defaults) }
        var map = loadDailyStudyActivity(defaults: defaults)
        let key = dayKey(for: date, calendar: calendar)
        map[key] = (map[key] ?? 0) + count
        defaults.set(map, forKey: dailyActivityKey)
        return map
    }

    public struct DailyActivityBar: Identifiable, Equatable, Sendable {
        public let id: String
        public let dayNumber: String
        public let count: Int
        public let isToday: Bool

        public init(id: String, dayNumber: String, count: Int, isToday: Bool) {
            self.id = id
            self.dayNumber = dayNumber
            self.count = count
            self.isToday = isToday
        }
    }

    public static func recent14DayActivity(
        activity: [String: Int],
        today: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> [DailyActivityBar] {
        let todayKey = dayKey(for: today, calendar: calendar)
        return (0..<14).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let key = dayKey(for: date, calendar: calendar)
            let dayNum = String(calendar.component(.day, from: date))
            return DailyActivityBar(id: key, dayNumber: dayNum, count: activity[key] ?? 0, isToday: key == todayKey)
        }
    }

    /// 仅允许为当天打卡，禁止补记昨天或提前打卡
    public static func canRecordCheckIn(
        for date: Date,
        today: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> Bool {
        dayKey(for: date, calendar: calendar) == dayKey(for: today, calendar: calendar)
    }

    /// 本机打卡分享文案（不含服务器或外链）
    public static func makeCheckInShareText(streak: Int, totalDays: Int, ru: Bool) -> String {
        if ru {
            return "Pangyi (локальная отметка): серия \(streak) дн., всего дней — \(totalDays). Учу русский каждый день!"
        }
        return "旁译俄语本机打卡：已连续坚持 \(streak) 天，累计打卡 \(totalDays) 天！"
    }

    public static let lastOpenedFeatureKey = "pangyi.home.lastOpenedFeature.v1"

    public static func saveLastOpenedFeature(_ id: String, defaults: UserDefaults = .standard) {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        defaults.set(trimmed, forKey: lastOpenedFeatureKey)
    }

    public static func loadLastOpenedFeature(defaults: UserDefaults = .standard) -> String? {
        guard let value = defaults.string(forKey: lastOpenedFeatureKey)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        return value
    }

    /// 统计本周（周一至今天）的累计学习次数
    public static func currentWeekTotal(
        activity: [String: Int],
        today: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> Int {
        var cal = calendar
        cal.firstWeekday = 2 // 周一为一周开始
        let weekday = cal.component(.weekday, from: today)
        let daysFromMonday = (weekday - 2 + 7) % 7
        var total = 0
        for offset in 0...daysFromMonday {
            if let date = cal.date(byAdding: .day, value: -offset, to: today) {
                total += max(0, activity[dayKey(for: date, calendar: cal)] ?? 0)
            }
        }
        return total
    }

}


public extension StudyRecordsEngine {
    public static let localPointsFormulaZh = "本机积分 = 累计打卡天数 × 20 + 累计每日学习次数 × 5（仅保存在本机，无商城、无服务器）"
    public static let localPointsFormulaRu = "Локальные очки = дни отметок × 20 + сумма ежедневных занятий × 5 (только на устройстве, без магазина и сервера)"

    public static func computeLocalPoints(checkInDates: [String], dailyActivity: [String: Int]) -> Int {
        let checkInDays = Set(checkInDates).count
        let totalSessions = dailyActivity.values.reduce(0, +)
        return checkInDays * 20 + totalSessions * 5
    }
}

// MARK: - Monthly Check-In Calendar Grid Helper

public struct CheckInCalendarDay: Identifiable, Equatable, Sendable {
    public let id: String
    public let dayNumber: Int
    public let isCheckedIn: Bool
    public let isToday: Bool

    public init(id: String, dayNumber: Int, isCheckedIn: Bool, isToday: Bool) {
        self.id = id
        self.dayNumber = dayNumber
        self.isCheckedIn = isCheckedIn
        self.isToday = isToday
    }
}

public extension StudyRecordsEngine {
    public static func monthGridDays(
        year: Int,
        month: Int,
        checkInDates: [String],
        today: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> (leadingEmptySlots: Int, days: [CheckInCalendarDay]) {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        guard let firstOfMonth = calendar.date(from: comps),
              let range = calendar.range(of: .day, in: .month, for: firstOfMonth) else {
            return (0, [])
        }
        // 1 = Sunday .. 7 = Saturday -> Monday-first 0..6
        let weekday = calendar.component(.weekday, from: firstOfMonth)
        let leading = (weekday + 5) % 7
        let checkedSet = Set(checkInDates)
        let todayKey = dayKey(for: today, calendar: calendar)

        let days: [CheckInCalendarDay] = range.compactMap { day in
            var dc = comps
            dc.day = day
            guard let d = calendar.date(from: dc) else { return nil }
            let key = dayKey(for: d, calendar: calendar)
            return CheckInCalendarDay(
                id: key,
                dayNumber: day,
                isCheckedIn: checkedSet.contains(key),
                isToday: key == todayKey
            )
        }
        return (leading, days)
    }
}

// MARK: - Derived Today Tasks (No Fake Checkboxes) & 14-Day Activity Helper

public struct TodayDerivedTask: Identifiable, Equatable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let isCompleted: Bool

    public init(id: String, titleZh: String, titleRu: String, isCompleted: Bool) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.isCompleted = isCompleted
    }
}

public struct DailyActivityPoint: Identifiable, Equatable, Sendable {
    public let id: String
    public let dayLabel: String
    public let count: Int

    public init(id: String, dayLabel: String, count: Int) {
        self.id = id
        self.dayLabel = dayLabel
        self.count = count
    }
}

public extension StudyRecordsEngine {
    public static let lastReviewDayKey = "pangyi.records.lastReviewDay.v1"
    public static let lastSpellingDayKey = "pangyi.records.lastSpellingDay.v1"

    public static func markReviewedToday(today: Date = Date(), defaults: UserDefaults = .standard) {
        defaults.set(dayKey(for: today), forKey: lastReviewDayKey)
    }

    public static func hasReviewedToday(today: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: lastReviewDayKey) == dayKey(for: today)
    }

    public static func markSpellingAnsweredToday(today: Date = Date(), defaults: UserDefaults = .standard) {
        defaults.set(dayKey(for: today), forKey: lastSpellingDayKey)
    }

    public static func hasAnsweredSpellingToday(today: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: lastSpellingDayKey) == dayKey(for: today)
    }

    public static func deriveTodayTasks(
        checkInDates: [String],
        reviewedToday: Bool,
        spellingAnsweredToday: Bool,
        today: Date = Date()
    ) -> [TodayDerivedTask] {
        let todayKey = dayKey(for: today)
        let checkedIn = checkInDates.contains(todayKey)
        return [
            TodayDerivedTask(
                id: "task-checkin",
                titleZh: "完成今日打卡",
                titleRu: "Отметиться сегодня",
                isCompleted: checkedIn
            ),
            TodayDerivedTask(
                id: "task-review",
                titleZh: "复习至少 1 张到期卡片",
                titleRu: "Повторить хотя бы 1 карточку на сегодня",
                isCompleted: reviewedToday
            ),
            TodayDerivedTask(
                id: "task-spelling",
                titleZh: "在拼写练习中答过至少 1 个词",
                titleRu: "Ответить хотя бы на 1 слово в правописании",
                isCompleted: spellingAnsweredToday
            )
        ]
    }

    public static func recent14DaysActivity(
        activity: [String: Int],
        today: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> [DailyActivityPoint] {
        (0..<14).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let key = dayKey(for: date, calendar: calendar)
            let dayNum = calendar.component(.day, from: date)
            let monthNum = calendar.component(.month, from: date)
            return DailyActivityPoint(
                id: key,
                dayLabel: "\(monthNum)/\(dayNum)",
                count: max(0, activity[key] ?? 0)
            )
        }
    }
}


// MARK: - X16 System Entry Deep-Link Router

public enum PangyiDeepLink: Equatable, Sendable {
    case tab(String)
    case feature(String)

    public static let supportedTabs: Set<String> = ["study", "dictionary", "review", "profile"]

    /// 严格校验 pangyi://tab/<id> 与 pangyi://feature/<id>，拒绝未知 scheme/host 或未登记功能 ID
    public static func parse(_ url: URL, allowedFeatureIDs: Set<String>) -> PangyiDeepLink? {
        guard url.scheme?.lowercased() == "pangyi",
              let host = url.host?.lowercased() else {
            return nil
        }
        let target = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !target.isEmpty else { return nil }
        switch host {
        case "tab":
            return supportedTabs.contains(target) ? .tab(target) : nil
        case "feature":
            return allowedFeatureIDs.contains(target) ? .feature(target) : nil
        default:
            return nil
        }
    }
}
