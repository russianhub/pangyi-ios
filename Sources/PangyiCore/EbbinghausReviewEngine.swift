import Foundation

public enum EbbinghausIntensity: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case gentle
    case standard
    case sprint

    public var id: String { rawValue }

    public var titleZh: String {
        switch self {
        case .gentle: return "轻松巩固（间隔较宽）"
        case .standard: return "标准艾宾浩斯曲线"
        case .sprint: return "考试冲刺（高频强化）"
        }
    }

    public var titleRu: String {
        switch self {
        case .gentle: return "Спокойный ритм"
        case .standard: return "Классический Эббингауз"
        case .sprint: return "Интенсив к экзамену"
        }
    }

    public var intervalMultiplier: Double {
        switch self {
        case .gentle: return 1.25
        case .standard: return 1.0
        case .sprint: return 0.72
        }
    }
}

public enum EbbinghausGrade: String, CaseIterable, Identifiable, Sendable {
    case again
    case hard
    case good
    case easy

    public var id: String { rawValue }

    public var titleZh: String {
        switch self {
        case .again: return "重来"
        case .hard: return "模糊"
        case .good: return "记住"
        case .easy: return "秒杀"
        }
    }

    public var titleRu: String {
        switch self {
        case .again: return "Снова"
        case .hard: return "Трудно"
        case .good: return "Помню"
        case .easy: return "Легко"
        }
    }

    public var hintZh: String {
        switch self {
        case .again: return "5分钟后"
        case .hard: return "明天强化"
        case .good: return "按曲线拉长"
        case .easy: return "直接跳级"
        }
    }
}

public struct StarterReviewDeck: Identifiable, Sendable, Equatable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let subtitleZh: String
    public let iconName: String
    public let items: [StudyItem]

    public init(
        id: String,
        titleZh: String,
        titleRu: String,
        subtitleZh: String,
        iconName: String,
        items: [StudyItem]
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.subtitleZh = subtitleZh
        self.iconName = iconName
        self.items = items
    }
}

public struct FlashBlitzQuestion: Identifiable, Sendable, Hashable {
    public let id: String
    public let promptRussian: String
    public let promptStressed: String
    public let options: [String]
    public let correctOption: String

    public init(
        id: String,
        promptRussian: String,
        promptStressed: String,
        options: [String],
        correctOption: String
    ) {
        self.id = id
        self.promptRussian = promptRussian
        self.promptStressed = promptStressed
        self.options = options
        self.correctOption = correctOption
    }
}


public struct MemoryRank: Sendable, Equatable {
    public let titleZh: String
    public let titleRu: String
    public let iconName: String
    public let nextMilestoneZh: String

    public init(titleZh: String, titleRu: String, iconName: String, nextMilestoneZh: String) {
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.iconName = iconName
        self.nextMilestoneZh = nextMilestoneZh
    }
}

public struct ReviewDashboardSnapshot: Sendable, Equatable {
    public let dueCount: Int
    public let reviewedTodayCount: Int
    public let masteredCount: Int
    public let upcomingCount: Int
    public let recommendedCount: Int
    public let totalSavedCount: Int
    public let dailyGoalCount: Int
    public let retentionPercent: Int
    public let streakDays: Int
    public let activeStageLabelZh: String
    public let activeStageLabelRu: String

    public var dailyGoalProgress: Double {
        guard dailyGoalCount > 0 else { return 0 }
        return min(1.0, Double(reviewedTodayCount) / Double(dailyGoalCount))
    }
}

public enum EbbinghausReviewEngine {
    /// Classic Ebbinghaus forgetting curve (without review) across 7 checkpoints: 0h, 1h, 12h, 1d, 2d, 4d, 7d.
    public static let forgettingCurveWithoutReview: [Double] = [1.0, 0.56, 0.36, 0.31, 0.27, 0.23, 0.20]

    /// Reinforced retention curve with Pangyi spaced-repetition review at Ebbinghaus checkpoints.
    public static let retentionCurveWithReview: [Double] = [1.0, 0.94, 0.92, 0.90, 0.89, 0.88, 0.91]

    public static let checkpointLabelsZh: [String] = ["初学", "1时", "12时", "1天", "2天", "4天", "7天"]
    public static let checkpointLabelsRu: [String] = ["0ч", "1ч", "12ч", "1д", "2д", "4д", "7д"]

    public static let starterDecks: [StarterReviewDeck] = [
        StarterReviewDeck(
            id: "starter-a1-core",
            titleZh: "A1 高频必背",
            titleRu: "Топ-слова A1",
            subtitleZh: "6 个零基础最常用核心词",
            iconName: "sparkles",
            items: [
                StudyItem(id: "starter:spasibo", kind: .word, russianText: "спасибо", stressedText: "спаси́бо", chineseMeaning: "谢谢"),
                StudyItem(id: "starter:pozhaluysta", kind: .word, russianText: "пожалуйста", stressedText: "пожа́луйста", chineseMeaning: "请；不客气"),
                StudyItem(id: "starter:khorosho", kind: .word, russianText: "хорошо", stressedText: "хорошо́", chineseMeaning: "好；不错"),
                StudyItem(id: "starter:segodnya", kind: .word, russianText: "сегодня", stressedText: "сего́дня", chineseMeaning: "今天"),
                StudyItem(id: "starter:vremya", kind: .word, russianText: "время", stressedText: "вре́мя", chineseMeaning: "时间"),
                StudyItem(id: "starter:drug", kind: .word, russianText: "друг", stressedText: "друг", chineseMeaning: "朋友"),
            ]
        ),
        StarterReviewDeck(
            id: "starter-exam-verbs",
            titleZh: "高考核心动词",
            titleRu: "Глаголы экзамена",
            subtitleZh: "6 个完形/单选高频支配动词",
            iconName: "bolt.circle.fill",
            items: [
                StudyItem(id: "starter:zanimatsya", kind: .word, russianText: "заниматься", stressedText: "занима́ться", chineseMeaning: "从事；学习（+五格）"),
                StudyItem(id: "starter:interesovatsya", kind: .word, russianText: "интересоваться", stressedText: "интересова́ться", chineseMeaning: "对…感兴趣（+五格）"),
                StudyItem(id: "starter:blagodarit", kind: .word, russianText: "благодарить", stressedText: "благодари́ть", chineseMeaning: "感谢（+四格）"),
                StudyItem(id: "starter:uspevat", kind: .word, russianText: "успевать", stressedText: "успева́ть", chineseMeaning: "来得及；赶上"),
                StudyItem(id: "starter:sravnivat", kind: .word, russianText: "сравнивать", stressedText: "сра́внивать", chineseMeaning: "比较；对比"),
                StudyItem(id: "starter:gorditsya", kind: .word, russianText: "гордиться", stressedText: "горди́ться", chineseMeaning: "以…为自豪（+五格）"),
            ]
        ),
        StarterReviewDeck(
            id: "starter-speaking-life",
            titleZh: "口语救命表达",
            titleRu: "Живые фразы",
            subtitleZh: "6 句地道日常俄语高频句",
            iconName: "bubble.left.and.bubble.right.fill",
            items: [
                StudyItem(id: "starter:kak-dela", kind: .sentence, russianText: "Как дела?", stressedText: "Как дела́?", chineseMeaning: "最近怎么样？"),
                StudyItem(id: "starter:s-udovolstviem", kind: .sentence, russianText: "С удовольствием!", stressedText: "С удово́льствием!", chineseMeaning: "乐意之至！"),
                StudyItem(id: "starter:ne-bespokoytes", kind: .sentence, russianText: "Не беспокойтесь.", stressedText: "Не беспоко́йтесь.", chineseMeaning: "别担心。"),
                StudyItem(id: "starter:skolko-stoit", kind: .sentence, russianText: "Сколько это стоит?", stressedText: "Ско́лько э́то сто́ит?", chineseMeaning: "这个多少钱？"),
                StudyItem(id: "starter:ya-ponimayu", kind: .sentence, russianText: "Я всё понимаю.", stressedText: "Я всё понима́ю.", chineseMeaning: "我都明白。"),
                StudyItem(id: "starter:do-vstrechi", kind: .sentence, russianText: "До скорой встречи!", stressedText: "До ско́рой встре́чи!", chineseMeaning: "回头见！"),
            ]
        ),
    ]

    public static func buildSnapshot(
        allItems: [StudyItem],
        dueItems: [StudyItem],
        reviewedTodayCount: Int,
        streakDays: Int,
        dailyGoalCount: Int,
        now: Date = Date()
    ) -> ReviewDashboardSnapshot {
        let dueIDs = Set(dueItems.map(\.id))
        let masteredCount = allItems.filter { $0.reviewState.streak >= 3 }.count
        let upcomingCount = allItems.filter { !dueIDs.contains($0.id) && $0.reviewState.streak < 3 }.count
        let recommended = recommendedItems(from: allItems, dueItems: dueItems, now: now)

        // Compute estimated Ebbinghaus retention score
        let retention: Int
        if allItems.isEmpty {
            retention = 92
        } else {
            let scores: [Double] = allItems.map { item in
                let streakBoost = min(0.32, Double(item.reviewState.streak) * 0.08)
                let overdueHours = max(0, now.timeIntervalSince(item.reviewState.dueAt) / 3600.0)
                let decay = overdueHours > 0 ? min(0.45, log1p(overdueHours / 12.0) * 0.18) : 0.0
                return min(0.99, max(0.38, 0.68 + streakBoost - decay))
            }
            let avg = scores.reduce(0, +) / Double(scores.count)
            retention = Int((avg * 100.0).rounded())
        }

        let stageZh: String
        let stageRu: String
        if dueItems.count >= 10 {
            stageZh = "遗忘临界高峰 · 建议立即抢救 \(dueItems.count) 词"
            stageRu = "Пик забывания · повторите \(dueItems.count) слов"
        } else if !dueItems.isEmpty {
            stageZh = "黄金复习窗口 · 仅需 2 分钟巩固"
            stageRu = "Идеальное окно · 2 минуты на закрепление"
        } else if masteredCount > 0 {
            stageZh = "长期记忆稳固期 · 艾宾浩斯曲线健康"
            stageRu = "Долговременная память стабильна"
        } else {
            stageZh = "艾宾浩斯 7 节点引擎就绪 · 选词包立刻开练"
            stageRu = "Кривая Эббингауза готова к старту"
        }

        return ReviewDashboardSnapshot(
            dueCount: dueItems.count,
            reviewedTodayCount: reviewedTodayCount,
            masteredCount: masteredCount,
            upcomingCount: upcomingCount,
            recommendedCount: max(recommended.count, 6),
            totalSavedCount: allItems.count,
            dailyGoalCount: max(5, dailyGoalCount),
            retentionPercent: retention,
            streakDays: streakDays,
            activeStageLabelZh: stageZh,
            activeStageLabelRu: stageRu
        )
    }

    /// Prioritizes items closest to forgetting (low streak or soonest due) for smart recommendation.
    public static func recommendedItems(
        from allItems: [StudyItem],
        dueItems: [StudyItem],
        now: Date = Date(),
        limit: Int = 8
    ) -> [StudyItem] {
        if !allItems.isEmpty {
            let sorted = allItems.sorted { lhs, rhs in
                let lhsRisk = Double(max(0, 4 - lhs.reviewState.streak)) * 1000.0 - lhs.reviewState.dueAt.timeIntervalSince(now) / 3600.0
                let rhsRisk = Double(max(0, 4 - rhs.reviewState.streak)) * 1000.0 - rhs.reviewState.dueAt.timeIntervalSince(now) / 3600.0
                return lhsRisk > rhsRisk
            }
            return Array(sorted.prefix(limit))
        }
        return Array(starterDecks.flatMap(\.items).prefix(limit))
    }

    /// Builds a 60-second Flash Blitz quiz deck from user items (supplemented by curated DailyStudySpotlight words if needed).
    public static func buildBlitzQuestions(from userItems: [StudyItem], count: Int = 12) -> [FlashBlitzQuestion] {
        var pool: [(id: String, ru: String, stressed: String, zh: String)] = userItems.map {
            ($0.id, $0.russianText, $0.stressedText ?? $0.russianText, $0.chineseMeaning)
        }
        let existing = Set(pool.map { $0.ru.lowercased() })
        for word in DailyStudySpotlight.words where !existing.contains(word.plainRussian.lowercased()) {
            pool.append((word.id, word.plainRussian, word.russianStressed, word.meaningZh))
        }
        guard pool.count >= 4 else { return [] }

        let selected = Array(pool.shuffled().prefix(min(count, pool.count)))
        return selected.map { target in
            let distractors = pool
                .filter { $0.zh != target.zh }
                .shuffled()
                .prefix(3)
                .map(\.zh)
            let options = ([target.zh] + distractors).shuffled()
            return FlashBlitzQuestion(
                id: "blitz-\(target.id)-\(UUID().uuidString.prefix(6))",
                promptRussian: target.ru,
                promptStressed: target.stressed,
                options: options,
                correctOption: target.zh
            )
        }
    }

    public static func memoryRank(masteredCount: Int, streakDays: Int) -> MemoryRank {
        let score = masteredCount * 2 + streakDays * 3
        switch score {
        case 0..<15:
            return MemoryRank(
                titleZh: "俄语启航者",
                titleRu: "Новичок",
                iconName: "leaf.fill",
                nextMilestoneZh: "掌握 8 词或打卡 5 天晋级「词根猎手」"
            )
        case 15..<60:
            return MemoryRank(
                titleZh: "词根猎手",
                titleRu: "Знаток",
                iconName: "sparkles",
                nextMilestoneZh: "掌握 30 词晋级「艾宾浩斯大师」"
            )
        case 60..<180:
            return MemoryRank(
                titleZh: "艾宾浩斯大师",
                titleRu: "Мастер памяти",
                iconName: "crown.fill",
                nextMilestoneZh: "掌握 90 词晋级「俄语传奇词霸」"
            )
        default:
            return MemoryRank(
                titleZh: "俄语传奇词霸",
                titleRu: "Легенда",
                iconName: "trophy.fill",
                nextMilestoneZh: "已达最高记忆段位，保持连胜！"
            )
        }
    }
}
