import Foundation

public struct ListeningLine: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let speakerZh: String
    public let speakerRu: String
    public let ruText: String
    public let stressedRu: String
    public let zhText: String
    public let keyWords: [String]

    public init(
        id: String,
        speakerZh: String,
        speakerRu: String,
        ruText: String,
        stressedRu: String,
        zhText: String,
        keyWords: [String] = []
    ) {
        self.id = id
        self.speakerZh = speakerZh
        self.speakerRu = speakerRu
        self.ruText = ruText
        self.stressedRu = stressedRu
        self.zhText = zhText
        self.keyWords = keyWords
    }
}

public struct ListeningDialogue: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let level: String
    public let topicZh: String
    public let topicRu: String
    public let lines: [ListeningLine]

    public init(
        id: String,
        titleZh: String,
        titleRu: String,
        level: String,
        topicZh: String,
        topicRu: String,
        lines: [ListeningLine]
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.level = level
        self.topicZh = topicZh
        self.topicRu = topicRu
        self.lines = lines
    }
}

public enum ListeningCourseError: Error, Equatable, Sendable {
    case unsupportedVersion(Int)
    case unsupportedLanguage(String)
    case insufficientDialogues(Int)
    case duplicateID(String)
    case incompleteDialogue(String)
}

public struct ListeningCourse: Codable, Sendable, Equatable {
    public let version: Int
    public let language: String
    public let dialogues: [ListeningDialogue]

    public init(version: Int, language: String, dialogues: [ListeningDialogue]) {
        self.version = version
        self.language = language
        self.dialogues = dialogues
    }

    public static func decode(from data: Data) throws -> ListeningCourse {
        let course = try JSONDecoder().decode(ListeningCourse.self, from: data)
        try course.validate()
        return course
    }

    public func validate() throws {
        guard version == 1 else { throw ListeningCourseError.unsupportedVersion(version) }
        guard language == "ru" else { throw ListeningCourseError.unsupportedLanguage(language) }
        guard dialogues.count >= 6 else { throw ListeningCourseError.insufficientDialogues(dialogues.count) }

        var seenDialogues = Set<String>()
        var seenLines = Set<String>()
        for dlg in dialogues {
            guard !dlg.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ListeningCourseError.incompleteDialogue("empty id")
            }
            guard seenDialogues.insert(dlg.id).inserted else {
                throw ListeningCourseError.duplicateID(dlg.id)
            }
            guard dlg.lines.count >= 6,
                  !dlg.titleZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !dlg.titleRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ListeningCourseError.incompleteDialogue(dlg.id)
            }
            for line in dlg.lines {
                guard seenLines.insert(line.id).inserted else {
                    throw ListeningCourseError.duplicateID(line.id)
                }
                guard !line.ruText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !line.zhText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ListeningCourseError.incompleteDialogue(dlg.id)
                }
            }
        }
    }
}

// MARK: - Dictation Evaluator (Word & Full Sentence)

public enum DictationYoPolicy: String, Codable, CaseIterable, Sendable, Identifiable {
    case strict
    case lenient

    public var id: String { rawValue }
}

public struct DictationItem: Codable, Sendable, Equatable, Identifiable {
    public enum Mode: String, Codable, Sendable {
        case word
        case sentence
    }

    public let id: String
    public let mode: Mode
    public let russianTarget: String
    public let hintZh: String
    public let hintRu: String

    public init(id: String, mode: Mode, russianTarget: String, hintZh: String, hintRu: String) {
        self.id = id
        self.mode = mode
        self.russianTarget = russianTarget
        self.hintZh = hintZh
        self.hintRu = hintRu
    }
}

public struct DictationDiffSpan: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable {
        case match
        case missing
        case extra
    }

    public let id: Int
    public let kind: Kind
    public let text: String

    public init(id: Int, kind: Kind, text: String) {
        self.id = id
        self.kind = kind
        self.text = text
    }
}

public struct DictationEvaluation: Equatable, Sendable {
    public let isCorrect: Bool
    public let normalizedExpected: String
    public let normalizedActual: String
    public let diff: [DictationDiffSpan]

    public init(isCorrect: Bool, normalizedExpected: String, normalizedActual: String, diff: [DictationDiffSpan]) {
        self.isCorrect = isCorrect
        self.normalizedExpected = normalizedExpected
        self.normalizedActual = normalizedActual
        self.diff = diff
    }
}

public enum WordLevelDictationEvaluator {
    /// Normalizes Russian dictation text: strips optional combining acute accent, collapses whitespace, ignores punctuation, and applies strict/lenient ё policy.
    public static func normalize(_ text: String, yoPolicy: DictationYoPolicy) -> String {
        let stripped = RussianTextProcessor.stripAcuteAccents(from: text).lowercased()
        let allowed = stripped.unicodeScalars.map { scalar -> Character in
            if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) {
                return Character(scalar)
            }
            return " "
        }
        let collapsed = String(allowed)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        switch yoPolicy {
        case .strict:
            return collapsed
        case .lenient:
            return RussianTextProcessor.foldYoToYe(collapsed)
        }
    }

    public static func evaluate(expected: String, actual: String, yoPolicy: DictationYoPolicy) -> DictationEvaluation {
        let normExpected = normalize(expected, yoPolicy: yoPolicy)
        let normActual = normalize(actual, yoPolicy: yoPolicy)
        let isCorrect = !normExpected.isEmpty && normExpected == normActual
        let diff = characterDiff(expected: normExpected, actual: normActual)
        return DictationEvaluation(
            isCorrect: isCorrect,
            normalizedExpected: normExpected,
            normalizedActual: normActual,
            diff: diff
        )
    }

    private static func characterDiff(expected: String, actual: String) -> [DictationDiffSpan] {
        let a = Array(expected)
        let b = Array(actual)
        let m = a.count
        let n = b.count
        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        if m > 0 && n > 0 {
            for i in stride(from: m - 1, through: 0, by: -1) {
                for j in stride(from: n - 1, through: 0, by: -1) {
                    if a[i] == b[j] {
                        dp[i][j] = dp[i + 1][j + 1] + 1
                    } else {
                        dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                    }
                }
            }
        }

        var spans: [DictationDiffSpan] = []
        var i = 0
        var j = 0
        var nextID = 0
        func append(_ kind: DictationDiffSpan.Kind, _ ch: Character) {
            if let last = spans.last, last.kind == kind {
                spans[spans.count - 1] = DictationDiffSpan(id: last.id, kind: kind, text: last.text + String(ch))
            } else {
                spans.append(DictationDiffSpan(id: nextID, kind: kind, text: String(ch)))
                nextID += 1
            }
        }

        while i < m && j < n {
            if a[i] == b[j] {
                append(.match, a[i])
                i += 1
                j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                append(.missing, a[i])
                i += 1
            } else {
                append(.extra, b[j])
                j += 1
            }
        }
        while i < m {
            append(.missing, a[i])
            i += 1
        }
        while j < n {
            append(.extra, b[j])
            j += 1
        }
        return spans
    }
}

// MARK: - Mixed Chinese/Russian Speech Segmenter

public struct MixedSpeechSegment: Equatable, Sendable, Identifiable {
    public enum VoiceLanguage: String, Equatable, Sendable {
        case russian = "ru-RU"
        case chinese = "zh-CN"
    }

    public let id: Int
    public let language: VoiceLanguage
    public let text: String

    public init(id: Int, language: VoiceLanguage, text: String) {
        self.id = id
        self.language = language
        self.text = text
    }
}

public enum MixedSpeechSegmenter {
    /// Splits mixed Chinese/Russian text into ordered voice segments while preserving digits and punctuation.
    public static func segment(_ input: String, defaultLanguage: MixedSpeechSegment.VoiceLanguage = .russian) -> [MixedSpeechSegment] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var result: [MixedSpeechSegment] = []
        var currentLang: MixedSpeechSegment.VoiceLanguage?
        var buffer = ""
        var nextID = 0

        func flush() {
            let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                result.append(MixedSpeechSegment(id: nextID, language: currentLang ?? defaultLanguage, text: text))
                nextID += 1
            }
            buffer = ""
        }

        for scalar in trimmed.unicodeScalars {
            let detected = detectLanguage(of: scalar)
            if let detected {
                if let active = currentLang, active != detected {
                    flush()
                    currentLang = detected
                } else if currentLang == nil {
                    currentLang = detected
                }
            }
            buffer.unicodeScalars.append(scalar)
        }
        flush()
        return result
    }

    private static func detectLanguage(of scalar: UnicodeScalar) -> MixedSpeechSegment.VoiceLanguage? {
        let v = scalar.value
        if (0x0400...0x04FF).contains(v) || (0x0500...0x052F).contains(v) {
            return .russian
        }
        if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
            return .chinese
        }
        return nil
    }
}

// MARK: - Word Playlist Queue

public struct PlaylistWordItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let russian: String
    public let stressed: String?
    public let meaningZh: String

    public init(id: String, russian: String, stressed: String? = nil, meaningZh: String) {
        self.id = id
        self.russian = russian
        self.stressed = stressed
        self.meaningZh = meaningZh
    }
}

public struct WordPlaylistQueue: Equatable, Sendable {
    public private(set) var items: [PlaylistWordItem]
    public private(set) var currentIndex: Int
    public var isShuffled: Bool
    public var isLooping: Bool
    public var intervalSeconds: Double

    public init(
        items: [PlaylistWordItem],
        isShuffled: Bool = false,
        isLooping: Bool = true,
        intervalSeconds: Double = 1.5
    ) {
        self.items = items
        self.currentIndex = 0
        self.isShuffled = isShuffled
        self.isLooping = isLooping
        self.intervalSeconds = max(0.3, min(10.0, intervalSeconds))
    }

    public var currentItem: PlaylistWordItem? {
        guard items.indices.contains(currentIndex) else { return nil }
        return items[currentIndex]
    }

    @discardableResult
    public mutating func next() -> PlaylistWordItem? {
        guard !items.isEmpty else { return nil }
        if currentIndex + 1 < items.count {
            currentIndex += 1
            return items[currentIndex]
        } else if isLooping {
            currentIndex = 0
            return items[0]
        }
        return nil
    }

    @discardableResult
    public mutating func previous() -> PlaylistWordItem? {
        guard !items.isEmpty else { return nil }
        if currentIndex > 0 {
            currentIndex -= 1
        } else if isLooping {
            currentIndex = items.count - 1
        }
        return items[currentIndex]
    }
}


// MARK: - Listening Speech Rate Persistence

public enum ListeningSpeedStore {
    public static let storageKey = "pangyi.listening.rate.v1"
    public static let defaultRate: Double = 0.45

    public static func loadRate(defaults: UserDefaults = .standard) -> Double {
        guard let raw = defaults.object(forKey: storageKey) else { return defaultRate }
        let value: Double
        if let d = raw as? Double {
            value = d
        } else if let f = raw as? Float {
            value = Double(f)
        } else if let n = raw as? NSNumber {
            value = n.doubleValue
        } else {
            return defaultRate
        }
        return min(max(value, 0.25), 0.65)
    }

    public static func saveRate(_ rate: Double, defaults: UserDefaults = .standard) {
        let clamped = min(max(rate, 0.25), 0.65)
        defaults.set(clamped, forKey: storageKey)
    }
}

// MARK: - Device-Only Dictation Mistakes & Mixed Speech Speed Persistence

public enum DictationMistakesStore {
    public static let storageKey = "pangyi.dictation.mistakes.v1"

    public static func load(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    @discardableResult
    public static func recordWrong(itemID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        if !list.contains(itemID) {
            list.append(itemID)
            defaults.set(list, forKey: storageKey)
        }
        return list
    }

    @discardableResult
    public static func remove(itemID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        list.removeAll { $0 == itemID }
        defaults.set(list, forKey: storageKey)
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public enum MixedSpeechSpeedStore {
    public static let storageKey = "pangyi.mixedSpeech.rate.v1"
    public static let defaultRate: Double = 0.45

    public static func loadRate(defaults: UserDefaults = .standard) -> Double {
        guard let raw = defaults.object(forKey: storageKey) else { return defaultRate }
        let val: Double
        if let d = raw as? Double {
            val = d
        } else if let f = raw as? Float {
            val = Double(f)
        } else if let n = raw as? NSNumber {
            val = n.doubleValue
        } else {
            return defaultRate
        }
        return min(max(val, 0.30), 0.60)
    }

    public static func saveRate(_ rate: Double, defaults: UserDefaults = .standard) {
        let clamped = min(max(rate, 0.30), 0.60)
        defaults.set(clamped, forKey: storageKey)
    }
}

// MARK: - Device-Only Sentence Listening Position, Loop Word State & Sentence Quiz Store

public struct SentenceListeningPosition: Codable, Equatable, Sendable {
    public let dialogueID: String
    public let lineIndex: Int

    public init(dialogueID: String, lineIndex: Int) {
        self.dialogueID = dialogueID
        self.lineIndex = max(0, lineIndex)
    }
}

public enum SentenceListeningProgressStore {
    public static let storageKey = "pangyi.listening.sentence.lastPosition.v1"

    public static func load(defaults: UserDefaults = .standard) -> SentenceListeningPosition? {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(SentenceListeningPosition.self, from: data) else {
            return nil
        }
        return decoded
    }

    public static func save(dialogueID: String, lineIndex: Int, defaults: UserDefaults = .standard) {
        let pos = SentenceListeningPosition(dialogueID: dialogueID, lineIndex: lineIndex)
        if let data = try? JSONEncoder().encode(pos) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

public struct LoopWordStateSnapshot: Codable, Equatable, Sendable {
    public let lastWordID: String?
    public let isLooping: Bool

    public init(lastWordID: String? = nil, isLooping: Bool = true) {
        self.lastWordID = lastWordID
        self.isLooping = isLooping
    }
}

public enum LoopWordProgressStore {
    public static let storageKey = "pangyi.listening.loopWord.state.v1"

    public static func load(defaults: UserDefaults = .standard) -> LoopWordStateSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(LoopWordStateSnapshot.self, from: data) else {
            return LoopWordStateSnapshot()
        }
        return decoded
    }

    public static func save(lastWordID: String?, isLooping: Bool, defaults: UserDefaults = .standard) {
        let snap = LoopWordStateSnapshot(lastWordID: lastWordID, isLooping: isLooping)
        if let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

public struct SentenceListeningQuizSnapshot: Codable, Equatable, Sendable {
    public var scoresByDialogueID: [String: Int]
    public var wrongLineIDsByDialogueID: [String: [String]]

    public init(
        scoresByDialogueID: [String: Int] = [:],
        wrongLineIDsByDialogueID: [String: [String]] = [:]
    ) {
        self.scoresByDialogueID = scoresByDialogueID
        self.wrongLineIDsByDialogueID = wrongLineIDsByDialogueID
    }
}

public enum SentenceListeningQuizStore {
    public static let storageKey = "pangyi.listening.sentenceQuiz.v1"

    public static func load(defaults: UserDefaults = .standard) -> SentenceListeningQuizSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(SentenceListeningQuizSnapshot.self, from: data) else {
            return SentenceListeningQuizSnapshot()
        }
        return decoded
    }

    public static func saveResult(
        dialogueID: String,
        score: Int,
        wrongLineIDs: [String],
        defaults: UserDefaults = .standard
    ) {
        var snap = load(defaults: defaults)
        snap.scoresByDialogueID[dialogueID] = score
        snap.wrongLineIDsByDialogueID[dialogueID] = wrongLineIDs
        if let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

// MARK: - Device-Only Shadowed Sentence Marker & Loop Word Timer Minutes

public enum SentenceShadowedStore {
    public static let storageKey = "pangyi.listening.shadowedLineIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: storageKey) ?? [])
    }

    @discardableResult
    public static func markShadowed(lineID: String, defaults: UserDefaults = .standard) -> Set<String> {
        var set = load(defaults: defaults)
        set.insert(lineID)
        defaults.set(Array(set).sorted(), forKey: storageKey)
        return set
    }
}

public enum LoopWordTimerStore {
    public static let storageKey = "pangyi.listening.loopWord.timerMinutes.v1"

    public static func loadMinutes(defaults: UserDefaults = .standard) -> Int {
        guard let raw = defaults.object(forKey: storageKey) else { return 0 }
        if let i = raw as? Int { return max(0, i) }
        if let n = raw as? NSNumber { return max(0, n.intValue) }
        return 0
    }

    public static func saveMinutes(_ minutes: Int, defaults: UserDefaults = .standard) {
        defaults.set(max(0, minutes), forKey: storageKey)
    }
}


// MARK: - X13 Dictation Word-Level Accuracy Evaluator

public struct DictationAccuracyReport: Equatable, Sendable {
    public let matchedCount: Int
    public let expectedCount: Int
    public let missedWords: [String]

    public var accuracy: Double {
        guard expectedCount > 0 else { return 0 }
        return Double(matchedCount) / Double(expectedCount)
    }
}

public enum WordLevelDictationEvaluator {
    /// 容忍重音符、大小写、ё/е 与标点差异，按词级评估俄语听写准确率
    public static func evaluate(expected: String, actual: String) -> DictationAccuracyReport {
        let expWords = RussianTextProcessor.extractRussianWords(from: expected)
            .map { RussianTextProcessor.normalizedSearchKey(for: $0.surface) }
            .filter { !$0.isEmpty }
        var actualBag: [String: Int] = [:]
        for w in RussianTextProcessor.extractRussianWords(from: actual) {
            let k = RussianTextProcessor.normalizedSearchKey(for: w.surface)
            if !k.isEmpty { actualBag[k, default: 0] += 1 }
        }
        var matched = 0
        var missed: [String] = []
        for w in expWords {
            if let cnt = actualBag[w], cnt > 0 {
                matched += 1
                actualBag[w] = cnt - 1
            } else {
                missed.append(w)
            }
        }
        return DictationAccuracyReport(matchedCount: matched, expectedCount: expWords.count, missedWords: missed)
    }
}
