import Foundation

/// Pure Swift Russian linguistics helper: word-final consonant devoicing,
/// preposition case governance, common abbreviations, and essay orthography checks.
public enum PangyiRussianLinguisticsHelper {
    private static let finalDevoiceMap: [Character: String] = [
        "б": "п", "в": "ф", "г": "к", "д": "т", "ж": "ш", "з": "с"
    ]

    private static let prepositionCases: [String: [String]] = [
        "без": ["genitive"], "для": ["genitive"], "до": ["genitive"], "из": ["genitive"], "у": ["genitive"],
        "к": ["dative"], "по": ["dative", "accusative", "prepositional"],
        "в": ["accusative", "prepositional"], "на": ["accusative", "prepositional"],
        "с": ["genitive", "instrumental"], "о": ["prepositional", "accusative"],
        "при": ["prepositional"], "за": ["accusative", "instrumental"], "под": ["accusative", "instrumental"]
    ]

    private static let abbreviations: [String: String] = [
        "т. д.": "так далее（等等）",
        "т. п.": "тому подобное（诸如此类）",
        "и др.": "и другие（以及其他）",
        "т. е.": "то есть（也就是说）",
        "напр.": "например（例如）",
        "г.": "город / год（城市/年份）",
        "ул.": "улица（街道）",
        "кв.": "квартира（公寓/房号）",
        "тел.": "телефон（电话）",
        "руб.": "рубль（卢布）"
    ]

    public static func wordFinalDevoicedConsonant(_ word: String) -> String? {
        let clean = word.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "\u{0301}", with: "")
        guard let last = clean.last else { return nil }
        return finalDevoiceMap[last]
    }

    public static func lookupPrepositionCases(_ prep: String) -> [String] {
        prepositionCases[prep.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] ?? []
    }

    public static func expandAbbreviation(_ abbr: String) -> String? {
        abbreviations[abbr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
    }

    public static func annotateEssayOrthography(_ text: String) -> [String] {
        var codes: [String] = []
        if matches(text, pattern: #"[а-яё][a-z]|[a-z][а-яё]"#, caseInsensitive: true) {
            codes.append("MIXED_SCRIPT")
        }
        if matches(text, pattern: #"\s+,"#, caseInsensitive: false) {
            codes.append("SPACE_BEFORE_COMMA")
        }
        if matches(text, pattern: #"(?:жы|шы)"#, caseInsensitive: true) {
            codes.append("ORTHO_ZHY_SHY")
        }
        if !matches(text, pattern: #",\s*что(?=\s|$|[.,!?])"#, caseInsensitive: true)
            && matches(text, pattern: #"(?:^|\s)знаю\s+что(?=\s|$|[.,!?])"#, caseInsensitive: true) {
            codes.append("MISSING_COMMA_CHTO")
        }
        return codes
    }

    private static func matches(_ text: String, pattern: String, caseInsensitive: Bool) -> Bool {
        let opts: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else { return false }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }
}
