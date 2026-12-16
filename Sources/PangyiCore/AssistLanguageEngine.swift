import Foundation

public struct SlavicComparisonPhrase: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let category: String
    public let zh: String
    public let ru: String
    public let pl: String
    public let cs: String
    public let sr: String
    public let bg: String
    public let noteZh: String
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
