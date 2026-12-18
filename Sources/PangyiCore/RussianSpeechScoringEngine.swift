import Foundation

public enum SpeechWordMatchStatus: String, Equatable, Sendable {
    case exact
    case close
    case missed
}

public struct SpeechWordEvaluation: Identifiable, Equatable, Sendable {
    public let id: String
    public let targetDisplay: String
    public let normalizedTarget: String
    public let status: SpeechWordMatchStatus

    public init(id: String, targetDisplay: String, normalizedTarget: String, status: SpeechWordMatchStatus) {
        self.id = id
        self.targetDisplay = targetDisplay
        self.normalizedTarget = normalizedTarget
        self.status = status
    }
}

public struct RussianSpeechScoreResult: Equatable, Sendable {
    public let scorePercent: Int
    public let starRating: Int
    public let tierTitleZh: String
    public let tierTitleRu: String
    public let matchedWordCount: Int
    public let totalWordCount: Int
    public let recognizedTranscript: String
    public let wordEvaluations: [SpeechWordEvaluation]
    public let coachingTipZh: String

    public func tierTitle(ru: Bool) -> String { ru ? tierTitleRu : tierTitleZh }
}

/// On-device Russian shadowing pronunciation scorer that aligns a live SFSpeechRecognizer
/// transcript against a stress-marked target sentence with ё/е tolerance and edit-distance fallback.
public enum RussianSpeechScoringEngine {
    public static func evaluate(targetStressed: String, spokenTranscript: String) -> RussianSpeechScoreResult {
        let targetRawTokens = extractWordTokens(from: targetStressed)
        let spokenNormTokens = extractWordTokens(from: spokenTranscript).map(normalizeWord)

        guard !targetRawTokens.isEmpty else {
            return RussianSpeechScoreResult(
                scorePercent: 0,
                starRating: 1,
                tierTitleZh: "暂无目标句",
                tierTitleRu: "Нет текста",
                matchedWordCount: 0,
                totalWordCount: 0,
                recognizedTranscript: spokenTranscript,
                wordEvaluations: [],
                coachingTipZh: "请选择带俄语台词的句子后再开始跟读。"
            )
        }

        var remainingSpoken = spokenNormTokens
        var evaluations: [SpeechWordEvaluation] = []
        var weightedScore: Double = 0
        var matchedCount = 0

        for (idx, raw) in targetRawTokens.enumerated() {
            let norm = normalizeWord(raw)
            if let exactIdx = remainingSpoken.firstIndex(of: norm) {
                remainingSpoken.remove(at: exactIdx)
                evaluations.append(.init(id: "w-\(idx)-\(norm)", targetDisplay: raw, normalizedTarget: norm, status: .exact))
                weightedScore += 1.0
                matchedCount += 1
            } else if let closeIdx = remainingSpoken.firstIndex(where: { isClosePhoneticMatch(norm, $0) }) {
                remainingSpoken.remove(at: closeIdx)
                evaluations.append(.init(id: "w-\(idx)-\(norm)", targetDisplay: raw, normalizedTarget: norm, status: .close))
                weightedScore += 0.72
                matchedCount += 1
            } else {
                evaluations.append(.init(id: "w-\(idx)-\(norm)", targetDisplay: raw, normalizedTarget: norm, status: .missed))
            }
        }

        let percent = max(0, min(100, Int((weightedScore / Double(targetRawTokens.count) * 100.0).rounded())))
        let stars: Int
        let tierZh: String
        let tierRu: String
        switch percent {
        case 92...:
            stars = 5
            tierZh = "母语级流畅"
            tierRu = "Превосходно"
        case 78..<92:
            stars = 4
            tierZh = "清晰地道"
            tierRu = "Отлично"
        case 60..<78:
            stars = 3
            tierZh = "基本达标"
            tierRu = "Хорошо"
        case 35..<60:
            stars = 2
            tierZh = "需放慢跟读"
            tierRu = "Нужна практика"
        default:
            stars = 1
            tierZh = "建议开启 0.75× 慢速精听"
            tierRu = "Попробуйте медленнее"
        }

        let missedWords = evaluations.filter { $0.status == .missed }.map(\.targetDisplay)
        let tipZh: String
        if spokenNormTokens.isEmpty {
            tipZh = "暂未识别到俄语语音，请靠近麦克风并清晰朗读整句。"
        } else if missedWords.isEmpty {
            tipZh = "整句重音与词尾清晰命中！可以开启「角色扮演盲说模式」挑战脱稿。"
        } else {
            let focus = missedWords.prefix(3).joined(separator: "、")
            tipZh = "建议重点复读未命中词：\(focus)，注意元音重音与词尾清浊。"
        }

        return RussianSpeechScoreResult(
            scorePercent: percent,
            starRating: stars,
            tierTitleZh: tierZh,
            tierTitleRu: tierRu,
            matchedWordCount: matchedCount,
            totalWordCount: targetRawTokens.count,
            recognizedTranscript: spokenTranscript,
            wordEvaluations: evaluations,
            coachingTipZh: tipZh
        )
    }

    private static func extractWordTokens(from text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        for ch in text {
            let isStress = ch == "\u{0301}"
            let isLetterOrHyphen = ch.isLetter || ch.isNumber || (ch == "-" && !current.isEmpty)
            if isLetterOrHyphen || isStress {
                current.append(ch)
            } else if !current.isEmpty {
                let cleaned = current.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
                if !cleaned.isEmpty { tokens.append(cleaned) }
                current = ""
            }
        }
        if !current.isEmpty {
            let cleaned = current.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            if !cleaned.isEmpty { tokens.append(cleaned) }
        }
        return tokens
    }

    private static func normalizeWord(_ word: String) -> String {
        RussianTextProcessor.stripAcuteAccents(from: word)
            .lowercased()
            .replacingOccurrences(of: "ё", with: "е")
    }

    private static func isClosePhoneticMatch(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let maxLen = max(a.count, b.count)
        guard maxLen >= 4 else { return false }
        let dist = levenshtein(Array(a), Array(b))
        return dist <= (maxLen >= 7 ? 2 : 1)
    }

    private static func levenshtein(_ a: [Character], _ b: [Character]) -> Int {
        let m = a.count
        let n = b.count
        if m == 0 { return n }
        if n == 0 { return m }
        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)
        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            prev = curr
        }
        return prev[n]
    }
}
