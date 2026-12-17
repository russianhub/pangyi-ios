import Foundation

/// 俄语文本处理中识别出的单个文本片段，用于支持翻译结果“句内点词”与高亮定位
public struct RussianTextToken: Sendable, Equatable, Hashable {
    public enum Kind: Sendable, Equatable, Hashable {
        /// 纯俄语西里尔词（严格限定现代俄语 33 个字母，支持连字符复合词如 "кто-то", "по-русски"）
        case russianWord
        /// 中文汉字片段
        case chineseText
        /// 拉丁字母、数字或含非俄语西里尔字母（如 украинский "ї"）的词元
        case otherWord
        /// 空白符与标点符号（保留以无损重建原句与精确计算点击坐标）
        case separator
    }

    /// 原文片段（保留原始大小写及可能存在的重音符号）
    public let surface: String
    /// 面向词典/词形查询的归一化形式：小写、去除组合重音符（U+0301），保留 ё
    public let normalized: String
    /// 兼容检索键：在 normalized 基础上将 ё 折叠为 е（解决用户输入省略两点的问题）
    public let foldYoKey: String
    /// 片段类型
    public let kind: Kind
    /// 在原始字符串中的 UTF-16 区间（直接适配 SwiftUI AttributedString / TextKit 点击定位）
    public let utf16Range: NSRange
    /// 是否包含重音组合符（U+0301）
    public let hasAcuteAccent: Bool

    public init(
        surface: String,
        normalized: String,
        foldYoKey: String,
        kind: Kind,
        utf16Range: NSRange,
        hasAcuteAccent: Bool
    ) {
        self.surface = surface
        self.normalized = normalized
        self.foldYoKey = foldYoKey
        self.kind = kind
        self.utf16Range = utf16Range
        self.hasAcuteAccent = hasAcuteAccent
    }
}

/// 旁译俄语语言基础文本处理器（纯 Foundation，跨 Linux / iOS，无离线词库膨胀）
public enum RussianTextProcessor {
    /// Unicode 组合重音符（Combining Acute Accent, U+0301），俄语重音标准表示
    public static let combiningAcuteAccent: UnicodeScalar = "\u{0301}"
    /// 俄语元音集合（用于校验重音放置合法性）
    private static let russianVowels: Set<Character> = [
        "а", "е", "ё", "и", "о", "у", "ы", "э", "ю", "я",
        "А", "Е", "Ё", "И", "О", "У", "Ы", "Э", "Ю", "Я"
    ]

    /// 去除字符串中的俄语组合重音符（U+0301），用于精准查词与形态分析预处理
    public static func stripAcuteAccents(from text: String) -> String {
        let filtered = text.unicodeScalars.filter { $0 != combiningAcuteAccent }
        return String(String.UnicodeScalarView(filtered))
    }

    /// 标准化俄语单词：NFC 规范化 -> 去重音符 -> 俄语小写
    public static func normalizeRussianWord(_ word: String) -> String {
        let stripped = stripAcuteAccents(from: word).precomposedStringWithCanonicalMapping
        return stripped.lowercased(with: Locale(identifier: "ru_RU"))
    }

    /// 将 ё 折叠为 е，生成兼容查词键（注意：不可替代保留 ё 的原始展示与精确匹配）
    public static func foldYoToYe(_ text: String) -> String {
        text.replacingOccurrences(of: "ё", with: "е")
            .replacingOccurrences(of: "Ё", with: "Е")
    }

    /// 生成统一检索键：去首尾空白与折叠连续空白 -> 去组合重音符（U+0301）-> NFC -> 俄语小写 -> ё 折叠为 е
    public static func normalizedSearchKey(for text: String) -> String {
        let collapsed = text
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return foldYoToYe(normalizeRussianWord(collapsed))
    }

    /// 安全地在指定元音字符索引后插入标准重音符（U+0301）
    /// 若目标位置不是俄语元音或索引越界，返回 nil（防止破坏字符显示）
    public static func applyAcuteAccent(to word: String, atVowelCharacterIndex index: Int) -> String? {
        let clean = stripAcuteAccents(from: word)
        guard index >= 0, index < clean.count else { return nil }
        let chars = Array(clean)
        guard russianVowels.contains(chars[index]) else { return nil }

        var result = ""
        result.reserveCapacity(clean.count + 1)
        for (i, ch) in chars.enumerated() {
            result.append(ch)
            if i == index {
                result.unicodeScalars.append(combiningAcuteAccent)
            }
        }
        return result
    }

    /// 对中俄混合文本进行无损分词，保留标点与 UTF-16 偏移量，支持句内点击任意俄语单词
    public static func tokenize(_ text: String) -> [RussianTextToken] {
        guard !text.isEmpty else { return [] }

        var tokens: [RussianTextToken] = []
        let chars = Array(text)
        let utf16Offsets = computeUTF16Offsets(for: chars)
        var i = 0

        while i < chars.count {
            let start = i
            let current = chars[i]

            if isAnyCyrillicLetter(current) {
                i += 1
                while i < chars.count {
                    let ch = chars[i]
                    if isAnyCyrillicLetter(ch) {
                        i += 1
                    } else if isInnerHyphen(ch), i + 1 < chars.count, isAnyCyrillicLetter(chars[i + 1]) {
                        i += 1
                    } else {
                        break
                    }
                }
                let slice = chars[start..<i]
                let isStrictlyRussian = slice.allSatisfy { isRussianCyrillicLetter($0) || isInnerHyphen($0) }
                let tokenKind: RussianTextToken.Kind = isStrictlyRussian ? .russianWord : .otherWord
                tokens.append(makeToken(chars: chars, start: start, end: i, kind: tokenKind, offsets: utf16Offsets))
            } else if isChineseCharacter(current) {
                i += 1
                while i < chars.count, isChineseCharacter(chars[i]) {
                    i += 1
                }
                tokens.append(makeToken(chars: chars, start: start, end: i, kind: .chineseText, offsets: utf16Offsets))
            } else if isLatinOrDigit(current) {
                i += 1
                while i < chars.count, isLatinOrDigit(chars[i]) {
                    i += 1
                }
                tokens.append(makeToken(chars: chars, start: start, end: i, kind: .otherWord, offsets: utf16Offsets))
            } else {
                i += 1
                while i < chars.count,
                      !isAnyCyrillicLetter(chars[i]),
                      !isChineseCharacter(chars[i]),
                      !isLatinOrDigit(chars[i]) {
                    i += 1
                }
                tokens.append(makeToken(chars: chars, start: start, end: i, kind: .separator, offsets: utf16Offsets))
            }
        }

        return tokens
    }

    /// 便捷方法：仅提取句子中所有可点击的俄语词元
    public static func extractRussianWords(from text: String) -> [RussianTextToken] {
        tokenize(text).filter { $0.kind == .russianWord }
    }

    // MARK: - Private Helpers

    private static func makeToken(
        chars: [Character],
        start: Int,
        end: Int,
        kind: RussianTextToken.Kind,
        offsets: [Int]
    ) -> RussianTextToken {
        let surface = String(chars[start..<end])
        let hasAccent = surface.unicodeScalars.contains(combiningAcuteAccent)
        let normalized = (kind == .russianWord) ? normalizeRussianWord(surface) : surface
        let folded = (kind == .russianWord) ? foldYoToYe(normalized) : normalized
        let range = NSRange(location: offsets[start], length: offsets[end] - offsets[start])

        return RussianTextToken(
            surface: surface,
            normalized: normalized,
            foldYoKey: folded,
            kind: kind,
            utf16Range: range,
            hasAcuteAccent: hasAccent
        )
    }

    private static func computeUTF16Offsets(for chars: [Character]) -> [Int] {
        var offsets: [Int] = []
        offsets.reserveCapacity(chars.count + 1)
        var current = 0
        offsets.append(0)
        for ch in chars {
            current += ch.utf16.count
            offsets.append(current)
        }
        return offsets
    }

    /// 判断是否为西里尔字母区块字符（用于完整切分含非俄语西里尔字母的词，避免拆成碎片）
    private static func isAnyCyrillicLetter(_ ch: Character) -> Bool {
        guard let baseScalar = ch.unicodeScalars.first else { return false }
        let value = baseScalar.value
        return (0x0400...0x04FF).contains(value) && CharacterSet.letters.contains(baseScalar)
    }

    /// 严格判断是否为现代俄语 33 个字母（А-Я: 0x0410...0x042F, а-я: 0x0430...0x044F, Ё: 0x0401, ё: 0x0451）
    private static func isRussianCyrillicLetter(_ ch: Character) -> Bool {
        guard let baseScalar = ch.unicodeScalars.first else { return false }
        let v = baseScalar.value
        return (0x0410...0x044F).contains(v) || v == 0x0401 || v == 0x0451
    }

    private static func isInnerHyphen(_ ch: Character) -> Bool {
        ch == "-" || ch == "\u{2010}"
    }

    private static func isChineseCharacter(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first else { return false }
        let v = scalar.value
        return (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v)
    }

    private static func isLatinOrDigit(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first else { return false }
        let v = scalar.value
        let isAsciiLatin = (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v)
        let isAsciiDigit = (0x0030...0x0039).contains(v)
        return isAsciiLatin || isAsciiDigit
    }

    /// 跨进程稳定的 FNV-1a 64 位十六进制哈希，用于替代 Swift 随机化的 `String.hashValue` 作为持久化 ID
    public static func stableIDHash(for text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        let prime: UInt64 = 0x100000001b3
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return String(format: "%016llx", hash)
    }
}
