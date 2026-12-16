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
