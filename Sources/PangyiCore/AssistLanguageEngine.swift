import Foundation

public struct SlavicComparisonPhrase: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let category: String
    public let zh: String
    public let ru: String
    public let uk: String?
    public let be: String?
    public let pl: String
    public let cs: String
    public let sr: String
    public let bg: String
    public let noteZh: String

    public init(
        id: String,
        category: String,
        zh: String,
        ru: String,
        uk: String? = nil,
        be: String? = nil,
        pl: String,
        cs: String,
        sr: String,
        bg: String,
        noteZh: String
    ) {
        self.id = id
        self.category = category
        self.zh = zh
        self.ru = ru
        self.uk = uk
        self.be = be
        self.pl = pl
        self.cs = cs
        self.sr = sr
        self.bg = bg
        self.noteZh = noteZh
    }
}

public struct TutorQAItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let keywords: [String]
    public let questionZh: String
    public let answerZh: String
    public let exampleRu: String
    public let exampleZh: String
}

public struct DialogueExtraTurn: Codable, Equatable, Sendable {
    public let partnerRu: String
    public let partnerZh: String
    public let hintZh: String
    public let sampleReplyRu: String
    public let sampleReplyZh: String

    public init(partnerRu: String, partnerZh: String, hintZh: String, sampleReplyRu: String, sampleReplyZh: String) {
        self.partnerRu = partnerRu
        self.partnerZh = partnerZh
        self.hintZh = hintZh
        self.sampleReplyRu = sampleReplyRu
        self.sampleReplyZh = sampleReplyZh
    }
}

public struct DialoguePromptItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let topicZh: String
    public let partnerRu: String
    public let partnerZh: String
    public let hintZh: String
    public let sampleReplyRu: String
    public let sampleReplyZh: String
    public let followUpRu: String
    public let followUpZh: String
    public let extraTurns: [DialogueExtraTurn]?

    public var allTurns: [DialogueExtraTurn] {
        let first = DialogueExtraTurn(
            partnerRu: partnerRu,
            partnerZh: partnerZh,
            hintZh: hintZh,
            sampleReplyRu: sampleReplyRu,
            sampleReplyZh: sampleReplyZh
        )
        return [first] + (extraTurns ?? [])
    }
}

public struct AssistCourseDataset: Codable, Equatable, Sendable {
    public let version: Int
    public let sourceLabel: String
    public let cloudModelNotice: String
    public let slavicPhrases: [SlavicComparisonPhrase]
    public let tutorQA: [TutorQAItem]
    public let dialoguePrompts: [DialoguePromptItem]

    public static func decode(from data: Data) throws -> AssistCourseDataset {
        let dataset = try JSONDecoder().decode(AssistCourseDataset.self, from: data)
        guard dataset.version == 1,
              !dataset.slavicPhrases.isEmpty,
              !dataset.tutorQA.isEmpty,
              !dataset.dialoguePrompts.isEmpty else {
            throw ServiceError.invalidResponse
        }
        return dataset
    }
}

public struct SyntaxTokenAnalysis: Equatable, Identifiable, Sendable {
    public let id: String
    public let token: String
    public let roleZh: String
    public let detailZh: String
}

public enum RussianSyntaxAnalyzer {
    private static let subjectPronouns: Set<String> = ["я", "ты", "он", "она", "оно", "мы", "вы", "они"]
    private static let prepositionsCase: [String: String] = [
        "в": "前置词 в（+6格表静态地点 / +4格表方向）",
        "на": "前置词 на（+6格表静态地点 / +4格表方向）",
        "о": "前置词 о（+6格表谈论主题）",
        "об": "前置词 об（+6格表谈论主题）",
        "с": "前置词 с（+5格表伴随 / +2格表从……离开）",
        "из": "前置词 из（+2格表从内部出来）",
        "к": "前置词 к（+3格表朝向某人/某地）",
        "у": "前置词 у（+2格表所属或在某处旁）",
        "для": "前置词 для（+2格表为了）",
        "без": "前置词 без（+2格表没有）",
        "через": "前置词 через（+4格表经过/过一段时间）",
        "по": "前置词 по（+3格表沿着/按照）"
    ]
    private static let questionWords: Set<String> = ["кто", "что", "где", "куда", "откуда", "когда", "почему", "зачем", "как", "сколько", "какой", "какая", "какое", "какие"]
    private static let conjunctions: Set<String> = ["и", "а", "но", "или", "чтобы", "потому", "если", "когда"]

    public static func analyze(_ sentence: String) -> [SyntaxTokenAnalysis] {
        let rawTokens = sentence
            .components(separatedBy: CharacterSet.whitespacesAndNewlines)
            .map { $0.trimmingCharacters(in: CharacterSet.punctuationCharacters) }
            .filter { !$0.isEmpty }

        return rawTokens.enumerated().map { index, raw in
            let lower = RussianTextProcessor.stripAcuteAccents(from: raw).lowercased()
            let (role, detail): (String, String)
            if subjectPronouns.contains(lower) {
                role = "人称代词（主语候选）"
                detail = "第一格人称代词，常作句子的主语。"
            } else if let prepHint = prepositionsCase[lower] {
                role = "前置词"
                detail = prepHint
            } else if lower == "не" || lower == "нет" {
                role = "否定词"
                detail = lower == "нет" ? "表示“没有/不”，后接名词常配第2格。" : "否定小品词，通常位于被否定词前。"
            } else if questionWords.contains(lower) {
                role = "疑问词"
                detail = "引导特殊疑问句或从句。"
            } else if conjunctions.contains(lower) {
                role = "连接词"
                detail = "连接并列成分或复合句分句。"
            } else if lower.hasSuffix("ть") || lower.hasSuffix("ться") {
                role = "动词不定式"
                detail = "以 -ть/-ться 结尾，常作复合谓语或目的状语。"
            } else if lower.hasSuffix("ю") || lower.hasSuffix("ешь") || lower.hasSuffix("ишь") || lower.hasSuffix("ет") || lower.hasSuffix("ит") || lower.hasSuffix("ем") || lower.hasSuffix("им") || lower.hasSuffix("ют") || lower.hasSuffix("ят") || lower.hasSuffix("ал") || lower.hasSuffix("ала") || lower.hasSuffix("али") {
                role = "动词谓语候选"
                detail = "符合俄语常见人称变位或过去时词尾特征。"
            } else if lower.hasSuffix("ый") || lower.hasSuffix("ий") || lower.hasSuffix("ой") || lower.hasSuffix("ая") || lower.hasSuffix("яя") || lower.hasSuffix("ое") || lower.hasSuffix("ее") || lower.hasSuffix("ые") || lower.hasSuffix("ие") {
                role = "形容词候选"
                detail = "常见形容词性数格词尾，修饰名词。"
            } else {
                role = "实词（名词/副词）"
                detail = "结合上下文与前置词判断其性、数、格。"
            }
            return SyntaxTokenAnalysis(id: "\(index)-\(lower)", token: raw, roleZh: role, detailZh: detail)
        }
    }
}

public struct WritingIssue: Equatable, Identifiable, Sendable {
    public let id: String
    public let severity: String
    public let titleZh: String
    public let suggestionZh: String
}

public enum RussianWritingChecker {
    public static func check(_ text: String) -> [WritingIssue] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var issues: [WritingIssue] = []
        let normalized = RussianTextProcessor.stripAcuteAccents(from: trimmed)
        let lower = normalized.lowercased()

        if let first = trimmed.first, first.isLetter && first.isLowercase {
            issues.append(WritingIssue(
                id: "cap-start",
                severity: "格式",
                titleZh: "句首字母未大写",
                suggestionZh: "俄语句子开头应使用大写字母。"
            ))
        }

        if let last = trimmed.last, ![".", "!", "?", "…"].contains(last) {
            issues.append(WritingIssue(
                id: "end-punct",
                severity: "标点",
                titleZh: "缺少句末标点",
                suggestionZh: "建议在句末补充句号（.）、问号（?）或感叹号（!）。"
            ))
        }

        if trimmed.contains("  ") {
            issues.append(WritingIssue(
                id: "double-space",
                severity: "排版",
                titleZh: "存在连续空格",
                suggestionZh: "建议将连续空格合并为单个空格。"
            ))
        }

        let spellingRules: [(String, String, String)] = [
            ("жы", "жи", "正字法规则：ж 后写 и，不写 ы（жи-ши 规则）。"),
            ("шы", "ши", "正字法规则：ш 后写 и，不写 ы（жи-ши 规则）。"),
            ("чя", "ча", "正字法规则：ч 后写 а，不写 я（ча-ща 规则）。"),
            ("щя", "ща", "正字法规则：щ 后写 а，不写 я（ча-ща 规则）。"),
            ("чю", "чу", "正字法规则：ч 后写 у，不写 ю（чу-щу 规则）。"),
            ("щю", "щу", "正字法规则：щ 后写 у，不写 ю（чу-щу 规则）。")
        ]
        for (bad, good, rule) in spellingRules where lower.contains(bad) {
            issues.append(WritingIssue(
                id: "ortho-\(bad)",
                severity: "拼写",
                titleZh: "疑似违反正字法：发现「\(bad)」",
                suggestionZh: "\(rule) 请检查是否应写作「\(good)」。"
            ))
        }

        if trimmed.contains(" ,") || trimmed.contains(" .") || trimmed.contains(" ?") || trimmed.contains(" !") {
            issues.append(WritingIssue(
                id: "space-before-punct",
                severity: "标点",
                titleZh: "标点符号前存在多余空格",
                suggestionZh: "俄语逗号、句号、问号与感叹号前不应留空格。"
            ))
        }

        let words = trimmed.split(whereSeparator: { $0.isWhitespace })
        if words.count > 18 {
            issues.append(WritingIssue(
                id: "long-sentence",
                severity: "可读性",
                titleZh: "单句偏长（\(words.count) 词）",
                suggestionZh: "建议按意群拆分为两句，减少长句从句嵌套带来的格变错误。"
            ))
        }

        return issues
    }

    /// 本地一键应用基础格式与正字法修正（不调用云端模型）
    public static func autoFix(_ text: String) -> String {
        var out = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !out.isEmpty else { return "" }
        while out.contains("  ") {
            out = out.replacingOccurrences(of: "  ", with: " ")
        }
        for p in [",", ".", "?", "!"] {
            out = out.replacingOccurrences(of: " \(p)", with: p)
        }
        out = ensureSpaceAfterComma(out)
        let fixes: [(String, String)] = [
            ("жы", "жи"), ("шы", "ши"), ("чя", "ча"), ("щя", "ща"), ("чю", "чу"), ("щю", "щу"),
            ("Жы", "Жи"), ("Шы", "Ши"), ("Чя", "Ча"), ("Щя", "Ща"), ("Чю", "Чу"), ("Щю", "Щу")
        ]
        for (bad, good) in fixes {
            out = out.replacingOccurrences(of: bad, with: good)
        }
        if let first = out.first, first.isLetter && first.isLowercase {
            out = String(first).uppercased(with: Locale(identifier: "ru_RU")) + out.dropFirst()
        }
        if let last = out.last, ![".", "!", "?", "…"].contains(last) {
            out.append(".")
        }
        return out
    }
}

public enum LocalTutorMatcher {
    public static func search(query: String, items: [TutorQAItem]) -> [TutorQAItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items }
        let matched = items.filter { item in
            item.questionZh.lowercased().contains(q)
            || item.answerZh.lowercased().contains(q)
            || item.keywords.contains(where: { $0.lowercased().contains(q) || q.contains($0.lowercased()) })
        }
        return matched
    }
}


public struct WritingFixSuggestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let ruleTitleZh: String
    public let beforeSnippet: String
    public let afterSnippet: String
    public let appliedText: String

    public init(id: String, ruleTitleZh: String, beforeSnippet: String, afterSnippet: String, appliedText: String) {
        self.id = id
        self.ruleTitleZh = ruleTitleZh
        self.beforeSnippet = beforeSnippet
        self.afterSnippet = afterSnippet
        self.appliedText = appliedText
    }
}

public extension RussianWritingChecker {
    static func ensureSpaceAfterComma(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        for i in chars.indices {
            out.append(chars[i])
            if chars[i] == ",", i + 1 < chars.count {
                let next = chars[i + 1]
                if !next.isWhitespace && next != "\"" && next != "»" && next != ")" {
                    out.append(" ")
                }
            }
        }
        return out
    }

    static func suggestFixes(_ text: String) -> [WritingFixSuggestion] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var suggestions: [WritingFixSuggestion] = []

        if let first = trimmed.first, first.isLetter && first.isLowercase {
            let cap = String(first).uppercased(with: Locale(identifier: "ru_RU")) + trimmed.dropFirst()
            suggestions.append(WritingFixSuggestion(
                id: "fix-cap-start",
                ruleTitleZh: "句首字母大写",
                beforeSnippet: String(trimmed.prefix(12)),
                afterSnippet: String(cap.prefix(12)),
                appliedText: cap
            ))
        }

        let commaFixed = ensureSpaceAfterComma(trimmed)
        if commaFixed != trimmed {
            suggestions.append(WritingFixSuggestion(
                id: "fix-comma-space",
                ruleTitleZh: "逗号后补充空格",
                beforeSnippet: trimmed,
                afterSnippet: commaFixed,
                appliedText: commaFixed
            ))
        }

        let orthoPairs: [(String, String, String)] = [
            ("жы", "жи", "жи/ши 正字法"), ("шы", "ши", "жи/ши 正字法"),
            ("чя", "ча", "ча/ща 正字法"), ("щя", "ща", "ча/ща 正字法"),
            ("чю", "чу", "чу/щу 正字法"), ("щю", "щу", "чу/щу 正字法"),
            ("Жы", "Жи", "жи/ши 正字法"), ("Шы", "Ши", "жи/ши 正字法"),
            ("Чя", "Ча", "ча/ща 正字法"), ("Щя", "Ща", "ча/ща 正字法"),
            ("Чю", "Чу", "чу/щу 正字法"), ("Щю", "Щу", "чу/щу 正字法")
        ]
        for (bad, good, label) in orthoPairs where trimmed.contains(bad) {
            let fixed = trimmed.replacingOccurrences(of: bad, with: good)
            suggestions.append(WritingFixSuggestion(
                id: "fix-ortho-\(bad)",
                ruleTitleZh: "\(label)（\(bad) → \(good)）",
                beforeSnippet: bad,
                afterSnippet: good,
                appliedText: fixed
            ))
        }

        if let last = trimmed.last, ![".", "!", "?", "…"].contains(last) {
            let ended = trimmed + "."
            suggestions.append(WritingFixSuggestion(
                id: "fix-end-period",
                ruleTitleZh: "补充句末句号",
                beforeSnippet: String(trimmed.suffix(12)),
                afterSnippet: String(ended.suffix(13)),
                appliedText: ended
            ))
        }
        return suggestions
    }
}

public enum LocalTranslationTone: String, CaseIterable, Identifiable, Sendable {
    case idiomatic
    case formal
    case casual
    case classroom

    public var id: String { rawValue }
    public var labelZh: String {
        switch self {
        case .idiomatic: return "本地意译"
        case .formal: return "正式语气"
        case .casual: return "口语语气"
        case .classroom: return "课堂表达"
        }
    }
}

public struct LocalToneVariant: Identifiable, Equatable, Sendable {
    public let id: String
    public let tone: LocalTranslationTone
    public let labelZh: String
    public let text: String
    public let noteZh: String

    public init(id: String, tone: LocalTranslationTone, labelZh: String, text: String, noteZh: String) {
        self.id = id
        self.tone = tone
        self.labelZh = labelZh
        self.text = text
        self.noteZh = noteZh
    }
}

public enum LocalTranslationAlternativesEngine {
    private static let formalReplacements: [(String, String)] = [
        ("你好", "您好"), ("谢谢", "非常感谢"), ("再见", "再会"),
        ("Привет", "Здравствуйте"), ("Пока", "До свидания"), ("Спасибо", "Благодарю вас"),
        ("ты", "вы"), ("Ты", "Вы"), ("Скажи", "Скажите"), ("Помоги", "Помогите")
    ]
    private static let casualReplacements: [(String, String)] = [
        ("您好", "你好"), ("非常感谢", "谢啦"), ("请问", "问一下"),
        ("Здравствуйте", "Привет"), ("До свидания", "Пока"), ("Благодарю вас", "Спасибо"),
        ("Скажите, пожалуйста", "Слушай, скажи")
    ]
    private static let classroomReplacements: [(String, String)] = [
        ("请问", "老师，请问"), ("谢谢", "谢谢老师"), ("你好", "老师好"),
        ("Привет", "Добрый день"), ("Спасибо", "Большое спасибо")
    ]

    public static func applyReplacements(_ text: String, pairs: [(String, String)]) -> String {
        var out = text
        for (src, dst) in pairs {
            out = out.replacingOccurrences(of: src, with: dst)
        }
        return out
    }

    public static func buildLocalVariants(sourceText: String, literalTranslation: String?) -> [LocalToneVariant] {
        let base = (literalTranslation?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return [] }

        let idiomatic = applyReplacements(base, pairs: [("我想要", "我想来一份"), ("非常好的", "很棒的"), ("去到", "前往")])
        let formal = applyReplacements(base, pairs: formalReplacements)
        let casual = applyReplacements(base, pairs: casualReplacements)
        let classroom = applyReplacements(base, pairs: classroomReplacements)

        return [
            LocalToneVariant(id: "tone-idiomatic", tone: .idiomatic, labelZh: LocalTranslationTone.idiomatic.labelZh, text: idiomatic, noteZh: "基于本地短语替换表润色，不调用云端大模型。"),
            LocalToneVariant(id: "tone-formal", tone: .formal, labelZh: LocalTranslationTone.formal.labelZh, text: formal, noteZh: "使用尊称与书面礼貌替换表（如 вы / Здравствуйте / 您好）。"),
            LocalToneVariant(id: "tone-casual", tone: .casual, labelZh: LocalTranslationTone.casual.labelZh, text: casual, noteZh: "使用日常口语替换表（如 Привет / Пока）。"),
            LocalToneVariant(id: "tone-classroom", tone: .classroom, labelZh: LocalTranslationTone.classroom.labelZh, text: classroom, noteZh: "适合课堂提问与师生交流的礼貌句式。")
        ]
    }
}


public struct TutorQuestionHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let query: String
    public let askedAt: Date

    public init(id: String? = nil, query: String, askedAt: Date = Date()) {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id ?? clean.lowercased()
        self.query = clean
        self.askedAt = askedAt
    }
}

public enum TutorHistoryStore {
    public static let storageKey = "pangyi.tutor.history.v1"
    public static let maxEntries = 20

    public static func load(defaults: UserDefaults = .standard) -> [TutorQuestionHistoryEntry] {
        guard let data = defaults.data(forKey: storageKey) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([TutorQuestionHistoryEntry].self, from: data)) ?? []
    }

    @discardableResult
    public static func record(
        query: String,
        at date: Date = Date(),
        defaults: UserDefaults = .standard
    ) -> [TutorQuestionHistoryEntry] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return load(defaults: defaults) }
        var list = load(defaults: defaults)
        let entry = TutorQuestionHistoryEntry(query: clean, askedAt: date)
        list.removeAll { $0.id == entry.id }
        list.insert(entry, at: 0)
        if list.count > maxEntries {
            list = Array(list.prefix(maxEntries))
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(list) {
            defaults.set(data, forKey: storageKey)
        }
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

// MARK: - Device-Only Dialogue Partner Last Scenario Persistence

public enum DialoguePartnerScenarioStore {
    public static let storageKey = "pangyi.dialogue.partner.lastScenario.v1"

    public static func loadLastScenarioID(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func saveLastScenarioID(_ id: String, defaults: UserDefaults = .standard) {
        defaults.set(id, forKey: storageKey)
    }
}

// MARK: - Device-Only Assist Module Draft & Selection Stores

public enum SyntaxAnalyzerDraftStore {
    public static let storageKey = "pangyi.assist.syntax.lastSentence.v1"

    public static func load(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func save(_ sentence: String, defaults: UserDefaults = .standard) {
        defaults.set(sentence, forKey: storageKey)
    }
}

public struct WritingAcceptedSnapshot: Codable, Equatable, Sendable {
    public var text: String
    public var acceptedIDs: [String]

    public init(text: String = "", acceptedIDs: [String] = []) {
        self.text = text
        self.acceptedIDs = acceptedIDs
    }
}

public enum WritingAcceptedSuggestionsStore {
    public static let storageKey = "pangyi.assist.writing.accepted.v1"

    public static func load(forText text: String, defaults: UserDefaults = .standard) -> Set<String> {
        guard let data = defaults.data(forKey: storageKey),
              let snap = try? JSONDecoder().decode(WritingAcceptedSnapshot.self, from: data),
              snap.text == text else {
            return []
        }
        return Set(snap.acceptedIDs)
    }

    public static func save(text: String, acceptedIDs: Set<String>, defaults: UserDefaults = .standard) {
        let snap = WritingAcceptedSnapshot(text: text, acceptedIDs: Array(acceptedIDs).sorted())
        if let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: storageKey)
        }
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public enum AITranslateScenarioStore {
    public static let storageKey = "pangyi.assist.aiTranslate.lastScenario.v1"

    public static func loadLastScenarioID(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func saveLastScenarioID(_ id: String, defaults: UserDefaults = .standard) {
        defaults.set(id, forKey: storageKey)
    }
}

public enum BilingualCompareDraftStore {
    public static let storageKey = "pangyi.assist.compare.lastSource.v1"

    public static func load(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func save(_ text: String, defaults: UserDefaults = .standard) {
        defaults.set(text, forKey: storageKey)
    }
}
