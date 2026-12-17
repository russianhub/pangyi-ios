import Foundation

public struct StudyPoolWord: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let russian: String
    public let stressed: String
    public let meaningZh: String
    public let sourceTag: String

    public init(id: String, russian: String, stressed: String, meaningZh: String, sourceTag: String) {
        self.id = id
        self.russian = russian
        self.stressed = stressed
        self.meaningZh = meaningZh
        self.sourceTag = sourceTag
    }
}

public struct DailyStudyPlanConfig: Codable, Equatable, Sendable {
    public var dailyNewTarget: Int
    public var dailyReviewTarget: Int
    public var completedDrillsToday: Int
    public var completedGamesToday: Int
    public var completedSpellingToday: Int
    public var lastActiveDay: String

    public init(
        dailyNewTarget: Int = 15,
        dailyReviewTarget: Int = 20,
        completedDrillsToday: Int = 0,
        completedGamesToday: Int = 0,
        completedSpellingToday: Int = 0,
        lastActiveDay: String = ""
    ) {
        self.dailyNewTarget = max(5, min(100, dailyNewTarget))
        self.dailyReviewTarget = max(5, min(200, dailyReviewTarget))
        self.completedDrillsToday = completedDrillsToday
        self.completedGamesToday = completedGamesToday
        self.completedSpellingToday = completedSpellingToday
        self.lastActiveDay = lastActiveDay
    }

    public var totalDoneToday: Int {
        completedDrillsToday + completedGamesToday + completedSpellingToday
    }
}

public struct VocabDrillQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let target: StudyPoolWord
    public let choices: [StudyPoolWord]
    public let correctIndex: Int

    public init(id: String, target: StudyPoolWord, choices: [StudyPoolWord], correctIndex: Int) {
        self.id = id
        self.target = target
        self.choices = choices
        self.correctIndex = correctIndex
    }
}

public enum StudyLoopEngine {
    /// 合并现有词书与本地收藏词（去重），供精练/闯关/拼写共用
    public static func buildWordPool(books: [WordBook], favorites: [StudyItem]) -> [StudyPoolWord] {
        var seen = Set<String>()
        var result: [StudyPoolWord] = []

        for item in favorites where item.kind == .word {
            let key = RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(item.russianText))
            if !key.isEmpty, seen.insert(key).inserted {
                result.append(StudyPoolWord(
                    id: "fav:\(item.id)",
                    russian: item.russianText,
                    stressed: item.stressedText ?? item.russianText,
                    meaningZh: item.chineseMeaning,
                    sourceTag: "收藏"
                ))
            }
        }

        for book in books {
            for word in book.words {
                let key = RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(word.lemma))
                if !key.isEmpty, seen.insert(key).inserted {
                    result.append(StudyPoolWord(
                        id: "wb:\(word.id)",
                        russian: word.lemma,
                        stressed: word.stressed,
                        meaningZh: word.meaningZh,
                        sourceTag: book.titleZh
                    ))
                }
            }
        }
        return result
    }

    public static func buildDrillQuestions(from pool: [StudyPoolWord], limit: Int = 10) -> [VocabDrillQuestion] {
        guard pool.count >= 4 else { return [] }
        let selected = Array(pool.prefix(limit))
        return selected.enumerated().map { idx, target in
            var distractors: [StudyPoolWord] = []
            for offset in 1..<pool.count where distractors.count < 3 {
                let cand = pool[(idx + offset) % pool.count]
                if cand.id != target.id {
                    distractors.append(cand)
                }
            }
            var options = distractors
            let insertPos = idx % 4
            options.insert(target, at: min(insertPos, options.count))
            return VocabDrillQuestion(id: target.id, target: target, choices: options, correctIndex: min(insertPos, options.count - 1))
        }
    }

    public static func scrambledLetters(for word: String) -> [String] {
        let clean = RussianTextProcessor.stripAcuteAccents(from: word).lowercased()
        let chars = clean.map(String.init)
        guard chars.count > 1 else { return chars }
        var rotated = Array(chars.dropFirst()) + [chars[0]]
        if rotated == chars {
            rotated.reverse()
        }
        return rotated
    }

    public static func isSpellingMatch(input: String, target: String, lenientYo: Bool = true) -> Bool {
        let a = RussianTextProcessor.normalizeRussianWord(input.trimmingCharacters(in: .whitespacesAndNewlines))
        let b = RussianTextProcessor.normalizeRussianWord(target.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !a.isEmpty, !b.isEmpty else { return false }
        if lenientYo {
            return RussianTextProcessor.foldYoToYe(a) == RussianTextProcessor.foldYoToYe(b)
        }
        return a == b
    }
}

// MARK: - Device-Only Spelling Progress Persistence

public struct SpellingProgressSnapshot: Codable, Equatable, Sendable {
    public var lastBookID: String?
    public var answeredWordIDsByBookID: [String: [String]]

    public init(lastBookID: String? = nil, answeredWordIDsByBookID: [String: [String]] = [:]) {
        self.lastBookID = lastBookID
        self.answeredWordIDsByBookID = answeredWordIDsByBookID
    }
}

public enum SpellingProgressStore {
    public static let storageKey = "pangyi.spelling.progress.v1"

    public static func load(defaults: UserDefaults = .standard) -> SpellingProgressSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let snap = try? JSONDecoder().decode(SpellingProgressSnapshot.self, from: data) else {
            return SpellingProgressSnapshot()
        }
        return snap
    }

    public static func save(_ snapshot: SpellingProgressSnapshot, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: storageKey)
        }
    }

    public static func saveLastBookID(_ bookID: String, defaults: UserDefaults = .standard) {
        var snap = load(defaults: defaults)
        snap.lastBookID = bookID
        save(snap, defaults: defaults)
    }

    @discardableResult
    public static func recordAnswered(bookID: String, wordID: String, defaults: UserDefaults = .standard) -> SpellingProgressSnapshot {
        var snap = load(defaults: defaults)
        snap.lastBookID = bookID
        var list = snap.answeredWordIDsByBookID[bookID] ?? []
        if !list.contains(wordID) {
            list.append(wordID)
        }
        snap.answeredWordIDsByBookID[bookID] = list
        save(snap, defaults: defaults)
        return snap
    }

    public static func answeredIDs(for bookID: String, defaults: UserDefaults = .standard) -> Set<String> {
        Set(load(defaults: defaults).answeredWordIDsByBookID[bookID] ?? [])
    }

    public static func nextUnansweredIndex(in wordIDs: [String], bookID: String, defaults: UserDefaults = .standard) -> Int {
        guard !wordIDs.isEmpty else { return 0 }
        let answered = answeredIDs(for: bookID, defaults: defaults)
        if let idx = wordIDs.firstIndex(where: { !answered.contains($0) }) {
            return idx
        }
        return 0
    }

    public static func clear(bookID: String, defaults: UserDefaults = .standard) {
        var snap = load(defaults: defaults)
        snap.answeredWordIDsByBookID.removeValue(forKey: bookID)
        save(snap, defaults: defaults)
    }
}

// MARK: - Device-Only Vocab Drills Progress Persistence

public struct VocabDrillsProgressSnapshot: Codable, Equatable, Sendable {
    public var lastModeRaw: String?
    public var wrongWordIDs: [String]

    public init(lastModeRaw: String? = nil, wrongWordIDs: [String] = []) {
        self.lastModeRaw = lastModeRaw
        self.wrongWordIDs = wrongWordIDs
    }
}

public enum VocabDrillsProgressStore {
    public static let storageKey = "pangyi.drills.progress.v1"

    public static func load(defaults: UserDefaults = .standard) -> VocabDrillsProgressSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(VocabDrillsProgressSnapshot.self, from: data) else {
            return VocabDrillsProgressSnapshot()
        }
        return decoded
    }

    public static func save(_ snapshot: VocabDrillsProgressSnapshot, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: storageKey)
        }
    }

    public static func saveMode(_ modeRaw: String, defaults: UserDefaults = .standard) {
        var snap = load(defaults: defaults)
        snap.lastModeRaw = modeRaw
        save(snap, defaults: defaults)
    }

    @discardableResult
    public static func recordWrong(wordID: String, defaults: UserDefaults = .standard) -> [String] {
        var snap = load(defaults: defaults)
        if !snap.wrongWordIDs.contains(wordID) {
            snap.wrongWordIDs.append(wordID)
            save(snap, defaults: defaults)
        }
        return snap.wrongWordIDs
    }

    @discardableResult
    public static func removeWrong(wordID: String, defaults: UserDefaults = .standard) -> [String] {
        var snap = load(defaults: defaults)
        let before = snap.wrongWordIDs.count
        snap.wrongWordIDs.removeAll { $0 == wordID }
        if snap.wrongWordIDs.count != before {
            save(snap, defaults: defaults)
        }
        return snap.wrongWordIDs
    }

    public static func clearWrong(defaults: UserDefaults = .standard) {
        var snap = load(defaults: defaults)
        snap.wrongWordIDs = []
        save(snap, defaults: defaults)
    }
}

// MARK: - Device-Only Word Games Best Scores

public struct WordGamesBestScores: Codable, Equatable, Sendable {
    public var bestScrambleSeconds: Int?
    public var bestTimedScore: Int?
    public var bestSpotErrorScore: Int?

    public init(
        bestScrambleSeconds: Int? = nil,
        bestTimedScore: Int? = nil,
        bestSpotErrorScore: Int? = nil
    ) {
        self.bestScrambleSeconds = bestScrambleSeconds
        self.bestTimedScore = bestTimedScore
        self.bestSpotErrorScore = bestSpotErrorScore
    }
}

public enum WordGamesBestStore {
    public static let storageKey = "pangyi.games.best.v1"

    public static func load(defaults: UserDefaults = .standard) -> WordGamesBestScores {
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(WordGamesBestScores.self, from: data) {
            return decoded
        }
        return WordGamesBestScores()
    }

    public static func save(_ scores: WordGamesBestScores, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(scores) {
            defaults.set(data, forKey: storageKey)
        }
    }

    @discardableResult
    public static func recordScramble(seconds: Int, defaults: UserDefaults = .standard) -> WordGamesBestScores {
        let clamped = max(1, seconds)
        var scores = load(defaults: defaults)
        if scores.bestScrambleSeconds == nil || clamped < (scores.bestScrambleSeconds ?? Int.max) {
            scores.bestScrambleSeconds = clamped
            save(scores, defaults: defaults)
        }
        return scores
    }

    @discardableResult
    public static func recordTimed(score: Int, defaults: UserDefaults = .standard) -> WordGamesBestScores {
        let clamped = max(0, score)
        var scores = load(defaults: defaults)
        if scores.bestTimedScore == nil || clamped > (scores.bestTimedScore ?? -1) {
            scores.bestTimedScore = clamped
            save(scores, defaults: defaults)
        }
        return scores
    }

    @discardableResult
    public static func recordSpotError(score: Int, defaults: UserDefaults = .standard) -> WordGamesBestScores {
        let clamped = max(0, score)
        var scores = load(defaults: defaults)
        if scores.bestSpotErrorScore == nil || clamped > (scores.bestSpotErrorScore ?? -1) {
            scores.bestSpotErrorScore = clamped
            save(scores, defaults: defaults)
        }
        return scores
    }
}

// MARK: - Device-Only Study Plan Daily Goal Persistence

public enum StudyPlanGoalStore {
    public static let storageKey = "pangyi.studyPlan.dailyGoal.v1"
    public static let defaultGoal = 15

    public static func loadGoal(defaults: UserDefaults = .standard) -> Int {
        guard let raw = defaults.object(forKey: storageKey) else { return defaultGoal }
        let val: Int
        if let i = raw as? Int {
            val = i
        } else if let n = raw as? NSNumber {
            val = n.intValue
        } else {
            return defaultGoal
        }
        return min(max(val, 5), 100)
    }

    public static func saveGoal(_ goal: Int, defaults: UserDefaults = .standard) {
        defaults.set(min(max(goal, 5), 100), forKey: storageKey)
    }
}

// MARK: - Vocab Drills Pairing Mode (4 words per round, left Russian / right shuffled Chinese)

public struct VocabPairingItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let russian: String
    public let stressed: String
    public let meaningZh: String

    public init(id: String, russian: String, stressed: String, meaningZh: String) {
        self.id = id
        self.russian = russian
        self.stressed = stressed
        self.meaningZh = meaningZh
    }
}

public struct VocabPairingRound: Equatable, Sendable {
    public let leftItems: [VocabPairingItem]
    public let rightItems: [VocabPairingItem]

    public init(leftItems: [VocabPairingItem], rightItems: [VocabPairingItem]) {
        self.leftItems = leftItems
        self.rightItems = rightItems
    }
}

public extension StudyLoopEngine {
    public static func buildPairingRound(
        from pool: [StudyPoolWord],
        offset: Int = 0,
        count: Int = 4
    ) -> VocabPairingRound {
        guard !pool.isEmpty else { return VocabPairingRound(leftItems: [], rightItems: []) }
        let take = min(count, pool.count)
        var picked: [VocabPairingItem] = []
        var seen: Set<String> = []
        for i in 0..<pool.count where picked.count < take {
            let w = pool[(offset + i) % pool.count]
            if seen.insert(w.id).inserted {
                picked.append(VocabPairingItem(id: w.id, russian: w.russian, stressed: w.stressed, meaningZh: w.meaningZh))
            }
        }
        // Deterministic rotation/shuffle so right column order differs from left when take > 1
        var right = picked
        if right.count > 1 {
            let shift = max(1, (offset + 1) % right.count)
            right = Array(right[shift...]) + Array(right[..<shift])
            if right.count >= 4 {
                right.swapAt(0, 2)
            }
        }
        return VocabPairingRound(leftItems: picked, rightItems: right)
    }
}


// MARK: - X02 Learner Profile & First-Run Personalization

public enum LearnerLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case beginner
    case elementary
    case intermediate

    public var id: String { rawValue }

    public func title(ru: Bool) -> String {
        switch self {
        case .beginner: return ru ? "С нуля" : "零基础入门"
        case .elementary: return ru ? "Базовый (A1–A2)" : "基础巩固（A1–A2）"
        case .intermediate: return ru ? "Средний (B1+)" : "进阶提升（B1+）"
        }
    }
}

public enum LearnerGoal: String, Codable, CaseIterable, Identifiable, Sendable {
    case daily
    case exam
    case travel

    public var id: String { rawValue }

    public func title(ru: Bool) -> String {
        switch self {
        case .daily: return ru ? "Повседневное общение" : "日常学习"
        case .exam: return ru ? "Подготовка к экзамену" : "等级备考"
        case .travel: return ru ? "Путешествия и быт" : "出行与实用"
        }
    }
}

public struct LearnerProfile: Codable, Equatable, Sendable {
    public var level: LearnerLevel
    public var goal: LearnerGoal
    public var dailyMinutes: Int
    public var isOnboarded: Bool

    public init(
        level: LearnerLevel = .beginner,
        goal: LearnerGoal = .daily,
        dailyMinutes: Int = 15,
        isOnboarded: Bool = false
    ) {
        self.level = level
        self.goal = goal
        self.dailyMinutes = max(5, min(120, dailyMinutes))
        self.isOnboarded = isOnboarded
    }

    /// 返回与当前水平/目标匹配的 3 个核心推荐功能 ID（均为 LearningCatalog 现有可用入口）
    public func recommendedFeatureIDs() -> [String] {
        switch (level, goal) {
        case (.beginner, .travel):
            return ["alphabet", "translate", "scenario"]
        case (.beginner, .exam):
            return ["alphabet", "wordbooks", "grammar"]
        case (.beginner, .daily):
            return ["alphabet", "wordbooks", "listenSample"]
        case (.elementary, .exam):
            return ["wordbooks", "forms", "mock"]
        case (.elementary, .travel):
            return ["scenario", "translate", "listenSample"]
        case (.elementary, .daily):
            return ["wordbooks", "grammar", "drills"]
        case (.intermediate, .exam):
            return ["mock", "forms", "readingSample"]
        case (.intermediate, .travel):
            return ["scenario", "listenSample", "translate"]
        case (.intermediate, .daily):
            return ["readingSample", "drills", "grammar"]
        }
    }
}

public enum LearnerProfileStore {
    public static let storageKey = "pangyi.local.learner.profile"

    public static func load(defaults: UserDefaults = .standard) -> LearnerProfile {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(LearnerProfile.self, from: data) else {
            return LearnerProfile()
        }
        return decoded
    }

    public static func save(_ profile: LearnerProfile, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(profile) else { return }
        defaults.set(data, forKey: storageKey)
    }

    public static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}


// MARK: - X07 Real Study Loop Closing Summary

public struct StudyClosingSummary: Equatable, Sendable {
    public let remainingDue: Int
    public let mistakeCount: Int
    public let masteredCount: Int
    public let dailyGoalCount: Int
    public let nextFeatureID: String

    public init(
        remainingDue: Int,
        mistakeCount: Int,
        masteredCount: Int,
        dailyGoalCount: Int,
        nextFeatureID: String
    ) {
        self.remainingDue = remainingDue
        self.mistakeCount = mistakeCount
        self.masteredCount = masteredCount
        self.dailyGoalCount = dailyGoalCount
        self.nextFeatureID = nextFeatureID
    }
}

public extension StudyLoopEngine {
    /// 按「到期复习 -> 错题回练 -> 词汇精练/词书 -> 打卡」闭环计算下一步推荐路由
    static func buildClosingSummary(
        dueCount: Int,
        mistakeCount: Int,
        masteredCount: Int,
        dailyGoalCount: Int,
        totalSavedCount: Int
    ) -> StudyClosingSummary {
        let due = max(0, dueCount)
        let mistakes = max(0, mistakeCount)
        let mastered = max(0, masteredCount)
        let goal = max(1, dailyGoalCount)

        let nextRoute: String
        if due > 0 {
            nextRoute = "review"
        } else if mistakes > 0 {
            nextRoute = "mistakes"
        } else if totalSavedCount == 0 {
            nextRoute = "wordbooks"
        } else {
            nextRoute = "checkIn"
        }
        return StudyClosingSummary(
            remainingDue: due,
            mistakeCount: mistakes,
            masteredCount: mastered,
            dailyGoalCount: goal,
            nextFeatureID: nextRoute
        )
    }
}
