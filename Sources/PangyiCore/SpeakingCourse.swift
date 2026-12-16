import Foundation

public struct SpeakingOption: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let ruText: String
    public let stressedRu: String
    public let zhText: String
    public let isCorrect: Bool
    public let explanationZh: String
    public let explanationRu: String

    public init(
        id: String,
        ruText: String,
        stressedRu: String,
        zhText: String,
        isCorrect: Bool,
        explanationZh: String,
        explanationRu: String
    ) {
        self.id = id
        self.ruText = ruText
        self.stressedRu = stressedRu
        self.zhText = zhText
        self.isCorrect = isCorrect
        self.explanationZh = explanationZh
        self.explanationRu = explanationRu
    }

    public func explanation(ru: Bool) -> String {
        ru ? explanationRu : explanationZh
    }
}

public struct SpeakingTurn: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let partnerRoleZh: String
    public let partnerRoleRu: String
    public let partnerRu: String
    public let partnerStressedRu: String
    public let partnerZh: String
    public let options: [SpeakingOption]

    public init(
        id: String,
        partnerRoleZh: String,
        partnerRoleRu: String,
        partnerRu: String,
        partnerStressedRu: String,
        partnerZh: String,
        options: [SpeakingOption]
    ) {
        self.id = id
        self.partnerRoleZh = partnerRoleZh
        self.partnerRoleRu = partnerRoleRu
        self.partnerRu = partnerRu
        self.partnerStressedRu = partnerStressedRu
        self.partnerZh = partnerZh
        self.options = options
    }

    public func partnerRole(ru: Bool) -> String {
        ru ? partnerRoleRu : partnerRoleZh
    }

    public var correctOption: SpeakingOption? {
        options.first(where: \.isCorrect)
    }
}

public struct SpeakingScenario: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let category: String
    public let level: String
    public let titleZh: String
    public let titleRu: String
    public let summaryZh: String
    public let summaryRu: String
    public let turns: [SpeakingTurn]

    public init(
        id: String,
        category: String,
        level: String,
        titleZh: String,
        titleRu: String,
        summaryZh: String,
        summaryRu: String,
        turns: [SpeakingTurn]
    ) {
        self.id = id
        self.category = category
        self.level = level
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.summaryZh = summaryZh
        self.summaryRu = summaryRu
        self.turns = turns
    }

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
    public func summary(ru: Bool) -> String { ru ? summaryRu : summaryZh }
}

public struct SpeakingCourse: Codable, Equatable, Sendable {
    public let version: Int
    public let language: String
    public let scenarios: [SpeakingScenario]

    public init(version: Int, language: String, scenarios: [SpeakingScenario]) {
        self.version = version
        self.language = language
        self.scenarios = scenarios
    }

    public static func decode(from data: Data) throws -> SpeakingCourse {
        let course = try JSONDecoder().decode(SpeakingCourse.self, from: data)
        guard isValid(course) else {
            throw ServiceError.invalidResponse
        }
        return course
    }

    public static func isValid(_ course: SpeakingCourse) -> Bool {
        guard course.version == 1, course.language == "ru", course.scenarios.count >= 4 else {
            return false
        }
        let scenarioIDs = course.scenarios.map(\.id)
        guard Set(scenarioIDs).count == scenarioIDs.count else { return false }

        return course.scenarios.allSatisfy { scenario in
            guard !scenario.id.isEmpty, scenario.turns.count >= 6 else { return false }
            let turnIDs = scenario.turns.map(\.id)
            guard Set(turnIDs).count == turnIDs.count else { return false }
            return scenario.turns.allSatisfy { turn in
                guard !turn.partnerRu.isEmpty,
                      !turn.partnerZh.isEmpty,
                      turn.options.count == 3 else {
                    return false
                }
                let correctCount = turn.options.filter(\.isCorrect).count
                let optionIDs = Set(turn.options.map(\.id))
                return correctCount == 1 && optionIDs.count == 3
            }
        }
    }
}

/// 本机跟读评分结果：基于 RussianTextProcessor 归一化后的词元重合比例，绝不固定满分
public struct PronunciationEvaluation: Equatable, Sendable {
    public let score: Int
    public let overlapRatio: Double
    public let matchedWords: [String]
    public let missedWords: [String]
    public let extraWords: [String]
    public let targetWords: [String]
    public let recognizedWords: [String]

    public init(
        score: Int,
        overlapRatio: Double,
        matchedWords: [String],
        missedWords: [String],
        extraWords: [String],
        targetWords: [String],
        recognizedWords: [String]
    ) {
        self.score = score
        self.overlapRatio = overlapRatio
        self.matchedWords = matchedWords
        self.missedWords = missedWords
        self.extraWords = extraWords
        self.targetWords = targetWords
        self.recognizedWords = recognizedWords
    }
}

public enum PronunciationScorer {
    /// 使用 RussianTextProcessor 归一化后比对目标句与本机识别文本，按词元重合比例给分（0...100）
    public static func evaluate(recognized: String, target: String) -> PronunciationEvaluation {
        let targetTokens = RussianTextProcessor.extractRussianWords(from: target)
        let recognizedTokens = RussianTextProcessor.extractRussianWords(from: recognized)

        let targetNorm = targetTokens.map(\.foldYoKey)
        let recognizedNorm = recognizedTokens.map(\.foldYoKey)

        guard !targetNorm.isEmpty else {
            return PronunciationEvaluation(
                score: 0,
                overlapRatio: 0,
                matchedWords: [],
                missedWords: [],
                extraWords: recognizedTokens.map(\.normalized),
                targetWords: [],
                recognizedWords: recognizedTokens.map(\.normalized)
            )
        }

        // 统计识别词频，按多重集合匹配，避免重复说同一个词刷分
        var remainingCounts: [String: Int] = [:]
        for key in recognizedNorm {
            remainingCounts[key, default: 0] += 1
        }

        var matched: [String] = []
        var missed: [String] = []
        for (idx, key) in targetNorm.enumerated() {
            let display = targetTokens[idx].normalized
            if let count = remainingCounts[key], count > 0 {
                matched.append(display)
                remainingCounts[key] = count - 1
            } else {
                missed.append(display)
            }
        }

        var extra: [String] = []
        var targetCounts: [String: Int] = [:]
        for key in targetNorm {
            targetCounts[key, default: 0] += 1
        }
        for (idx, key) in recognizedNorm.enumerated() {
            if let count = targetCounts[key], count > 0 {
                targetCounts[key] = count - 1
            } else {
                extra.append(recognizedTokens[idx].normalized)
            }
        }

        let recall = Double(matched.count) / Double(targetNorm.count)
        let precision = recognizedNorm.isEmpty ? 0.0 : Double(matched.count) / Double(recognizedNorm.count)
        // 若识别结果夹杂大量无关词，按 F1 / 重合比例综合惩罚，防止靠念一整段无关词拿高分
        let ratio: Double
        if recall == 0 || precision == 0 {
            ratio = 0.0
        } else {
            ratio = (2.0 * precision * recall) / (precision + recall)
        }
        let score = max(0, min(100, Int((ratio * 100.0).rounded())))

        return PronunciationEvaluation(
            score: score,
            overlapRatio: ratio,
            matchedWords: matched,
            missedWords: missed,
            extraWords: extra,
            targetWords: targetTokens.map(\.normalized),
            recognizedWords: recognizedTokens.map(\.normalized)
        )
    }
}

/// 同声传译（逐句听译排练）双语字幕条目
public struct RehearsalSubtitleEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sourceText: String
    public let translatedText: String
    public let sourceLanguage: Language
    public let confirmedAt: Date

    public init(
        id: UUID = UUID(),
        sourceText: String,
        translatedText: String,
        sourceLanguage: Language,
        confirmedAt: Date = Date()
    ) {
        self.id = id
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.sourceLanguage = sourceLanguage
        self.confirmedAt = confirmedAt
    }

    public var russianText: String {
        sourceLanguage == .russian ? sourceText : translatedText
    }

    public var chineseText: String {
        sourceLanguage == .chinese ? sourceText : translatedText
    }
}


public enum SpeakingScenarioStore {
    public static let storageKey = "pangyi.speaking.lastScenarioID.v1"

    public static func loadLastScenarioID(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func saveLastScenarioID(_ id: String, defaults: UserDefaults = .standard) {
        defaults.set(id, forKey: storageKey)
    }
}

// MARK: - Device-Only Pronunciation Recent Scores & Simultaneous Subtitles History

public struct PronunciationScoreEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let phraseID: String
    public let phraseText: String
    public let score: Int
    public let recordedAt: Date

    public init(
        id: UUID = UUID(),
        phraseID: String,
        phraseText: String,
        score: Int,
        recordedAt: Date = Date()
    ) {
        self.id = id
        self.phraseID = phraseID
        self.phraseText = phraseText
        self.score = score
        self.recordedAt = recordedAt
    }
}

public enum PronunciationRecentScoresStore {
    public static let storageKey = "pangyi.pronunciation.recent.v1"
    public static let maxCount = 10

    public static func load(defaults: UserDefaults = .standard) -> [PronunciationScoreEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([PronunciationScoreEntry].self, from: data) else {
            return []
        }
        return Array(decoded.prefix(maxCount))
    }

    @discardableResult
    public static func record(
        phraseID: String,
        phraseText: String,
        score: Int,
        at date: Date = Date(),
        defaults: UserDefaults = .standard
    ) -> [PronunciationScoreEntry] {
        var list = load(defaults: defaults)
        list.insert(
            PronunciationScoreEntry(phraseID: phraseID, phraseText: phraseText, score: score, recordedAt: date),
            at: 0
        )
        if list.count > maxCount {
            list = Array(list.prefix(maxCount))
        }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: storageKey)
        }
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public enum SimultaneousHistoryStore {
    public static let storageKey = "pangyi.simultaneous.history.v1"
    public static let maxCount = 15

    public static func load(defaults: UserDefaults = .standard) -> [RehearsalSubtitleEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([RehearsalSubtitleEntry].self, from: data) else {
            return []
        }
        return Array(decoded.prefix(maxCount))
    }

    @discardableResult
    public static func record(
        _ entry: RehearsalSubtitleEntry,
        defaults: UserDefaults = .standard
    ) -> [RehearsalSubtitleEntry] {
        var list = load(defaults: defaults)
        list.insert(entry, at: 0)
        if list.count > maxCount {
            list = Array(list.prefix(maxCount))
        }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: storageKey)
        }
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

// MARK: - Device-Only Speaking Scenario Last Score Persistence (Separate from Last Scenario ID)

public enum SpeakingScenarioScoreStore {
    public static let storageKey = "pangyi.speaking.scenario.lastScore.v1"

    public static func loadAll(defaults: UserDefaults = .standard) -> [String: Int] {
        guard let raw = defaults.dictionary(forKey: storageKey) else { return [:] }
        var out: [String: Int] = [:]
        for (k, v) in raw {
            if let i = v as? Int {
                out[k] = i
            } else if let n = v as? NSNumber {
                out[k] = n.intValue
            }
        }
        return out
    }

    public static func lastScore(for scenarioID: String, defaults: UserDefaults = .standard) -> Int? {
        loadAll(defaults: defaults)[scenarioID]
    }

    public static func save(score: Int, for scenarioID: String, defaults: UserDefaults = .standard) {
        var all = loadAll(defaults: defaults)
        all[scenarioID] = max(0, score)
        defaults.set(all, forKey: storageKey)
    }
}

public extension SimultaneousHistoryStore {
    @discardableResult
    public static func delete(id: UUID, defaults: UserDefaults = .standard) -> [RehearsalSubtitleEntry] {
        var list = load(defaults: defaults)
        list.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: storageKey)
        }
        return list
    }
}
