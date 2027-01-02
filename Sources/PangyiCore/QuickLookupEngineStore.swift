import Foundation

// MARK: - Quick Lookup Tool Models

public enum QuickLookupToolKind: String, Codable, Sendable, Equatable {
    case mnemonic
    case morphology
    case web
    case settings
}

public enum QuickLookupPalette: String, Codable, Sendable, Equatable, CaseIterable {
    case amber
    case purple
    case crimson
    case ocean
    case indigo
    case teal
    case emerald
    case rose

    public var labelZh: String {
        switch self {
        case .amber: return "琥珀金"
        case .purple: return "曜石紫"
        case .crimson: return "朱砂红"
        case .ocean: return "蔚海蓝"
        case .indigo: return "深靛蓝"
        case .teal: return "青瓷绿"
        case .emerald: return "翡翠绿"
        case .rose: return "绯樱粉"
        }
    }
}

public struct QuickLookupTool: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public var titleZh: String
    public var titleRu: String
    public var subtitleZh: String
    public var iconName: String
    public var monogram: String?
    public var palette: QuickLookupPalette
    public var kind: QuickLookupToolKind
    public var urlTemplate: String?
    public var reverseUrlTemplate: String?
    public var homeURL: String?
    public var isEnabled: Bool
    public var isBuiltIn: Bool

    public init(
        id: String,
        titleZh: String,
        titleRu: String,
        subtitleZh: String = "",
        iconName: String,
        monogram: String? = nil,
        palette: QuickLookupPalette,
        kind: QuickLookupToolKind,
        urlTemplate: String? = nil,
        reverseUrlTemplate: String? = nil,
        homeURL: String? = nil,
        isEnabled: Bool = true,
        isBuiltIn: Bool = true
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.subtitleZh = subtitleZh
        self.iconName = iconName
        self.monogram = monogram
        self.palette = palette
        self.kind = kind
        self.urlTemplate = urlTemplate
        self.reverseUrlTemplate = reverseUrlTemplate
        self.homeURL = homeURL
        self.isEnabled = isEnabled
        self.isBuiltIn = isBuiltIn
    }

    public func subtitle(ru: Bool) -> String {
        guard ru else { return subtitleZh }
        switch id {
        case "builtin.mnemonic": return "Разбор по составу, корни и подсказки (офлайн)"
        case "builtin.morphology": return "Склонение, спряжение, курсив и озвучка"
        case "builtin.bkrs": return "Большой китайско-русский словарь (быстрый поиск)"
        case "builtin.qianyi": return "Онлайн-словарь и примеры употребления"
        case "builtin.deepl": return "Умный перевод RU⇄ZH в одно касание"
        case "builtin.reverso": return "Примеры перевода в живом контексте"
        case "builtin.yandex": return "Популярный русско-китайский переводчик"
        case "builtin.gramota": return "Справочный портал: орфография и ударения"
        case "builtin.wiktionary": return "Этимология, склонение и родственные слова"
        case "builtin.forvo": return "Живое произношение от носителей языка"
        case "builtin.settings": return "Настройка 6 кнопок и своих сайтов"
        default: return subtitleZh
        }
    }
}

// MARK: - Persistent Store & URL Resolver

public enum QuickLookupEngineStore {
    public static let storageKey = "pangyi.quickLookupTools.v1"
    public static let maxActiveActionSlots = 5

    public static var defaultTools: [QuickLookupTool] {
        [
            QuickLookupTool(
                id: "builtin.mnemonic",
                titleZh: "AI 记忆法",
                titleRu: "Мнемоника",
                subtitleZh: "构词拆解 + 词根助记 + 记忆口诀（秒开离线）",
                iconName: "lightbulb.max.fill",
                palette: .amber,
                kind: .mnemonic,
                isEnabled: true,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.morphology",
                titleZh: "变格变位",
                titleRu: "Формы",
                subtitleZh: "全形态六格/六人称表 + 手写体 + 点击朗读",
                iconName: "tablecells.fill",
                palette: .purple,
                kind: .morphology,
                isEnabled: true,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.bkrs",
                titleZh: "大BKRS",
                titleRu: "БКРС",
                subtitleZh: "权威俄汉大词典（应用内极速直达）",
                iconName: "book.closed.fill",
                monogram: "大",
                palette: .crimson,
                kind: .web,
                urlTemplate: "https://bkrs.info/slovo.php?ch={word}",
                reverseUrlTemplate: "https://bkrs.info/slovo.php?ch={word}",
                homeURL: "https://bkrs.info/",
                isEnabled: true,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.qianyi",
                titleZh: "千亿词霸",
                titleRu: "Qianyi",
                subtitleZh: "老牌俄语词霸在线查词与例句",
                iconName: "books.vertical.fill",
                palette: .ocean,
                kind: .web,
                urlTemplate: "https://www.qianyiciba.com/search?word={word}",
                reverseUrlTemplate: "https://www.qianyiciba.com/search?word={word}",
                homeURL: "https://www.qianyiciba.com/",
                isEnabled: true,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.deepl",
                titleZh: "DeepL",
                titleRu: "DeepL",
                subtitleZh: "智能识别俄⇄中方向，一键直译",
                iconName: "character.bubble.fill",
                palette: .indigo,
                kind: .web,
                urlTemplate: "https://www.deepl.com/translator#ru/zh-hans/{word}",
                reverseUrlTemplate: "https://www.deepl.com/translator#zh/ru/{word}",
                homeURL: "https://www.deepl.com/translator",
                isEnabled: true,
                isBuiltIn: true
            ),
            // Curated extra presets (1-tap enable in settings)
            QuickLookupTool(
                id: "builtin.reverso",
                titleZh: "Reverso",
                titleRu: "Reverso",
                subtitleZh: "地道双语语境例句库（自动识别方向）",
                iconName: "text.quote",
                palette: .emerald,
                kind: .web,
                urlTemplate: "https://context.reverso.net/translation/russian-chinese/{word}",
                reverseUrlTemplate: "https://context.reverso.net/translation/chinese-russian/{word}",
                homeURL: "https://context.reverso.net/translation/",
                isEnabled: false,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.yandex",
                titleZh: "Yandex",
                titleRu: "Яндекс",
                subtitleZh: "俄罗斯本土国民级词典与翻译",
                iconName: "globe.europe.africa.fill",
                monogram: "Я",
                palette: .rose,
                kind: .web,
                urlTemplate: "https://translate.yandex.com/?source_lang=ru&target_lang=zh&text={word}",
                reverseUrlTemplate: "https://translate.yandex.com/?source_lang=zh&target_lang=ru&text={word}",
                homeURL: "https://translate.yandex.com/",
                isEnabled: false,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.gramota",
                titleZh: "Gramota",
                titleRu: "Грамота",
                subtitleZh: "俄罗斯官方正字法与重音权威查证",
                iconName: "checkmark.seal.fill",
                palette: .teal,
                kind: .web,
                urlTemplate: "https://gramota.ru/poisk?query={word}&mode=slovari",
                reverseUrlTemplate: "https://gramota.ru/poisk?query={word}&mode=slovari",
                homeURL: "https://gramota.ru/",
                isEnabled: false,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.wiktionary",
                titleZh: "俄语维基",
                titleRu: "Викисловарь",
                subtitleZh: "俄语维基词典（词源、完整变格与同源词）",
                iconName: "text.book.closed.fill",
                palette: .ocean,
                kind: .web,
                urlTemplate: "https://ru.wiktionary.org/wiki/{word}",
                reverseUrlTemplate: "https://zh.wiktionary.org/wiki/{word}",
                homeURL: "https://ru.wiktionary.org/",
                isEnabled: false,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.forvo",
                titleZh: "Forvo发音",
                titleRu: "Forvo",
                subtitleZh: "俄罗斯母语者真人实录发音",
                iconName: "waveform.circle.fill",
                palette: .emerald,
                kind: .web,
                urlTemplate: "https://forvo.com/word/{word}/#ru",
                reverseUrlTemplate: "https://forvo.com/search/{word}/ru/",
                homeURL: "https://forvo.com/languages/ru/",
                isEnabled: false,
                isBuiltIn: true
            ),
            QuickLookupTool(
                id: "builtin.settings",
                titleZh: "引擎设置",
                titleRu: "Сайты",
                subtitleZh: "自定义 6 格工具坞、排序与添加任意网址",
                iconName: "slider.horizontal.3",
                palette: .teal,
                kind: .settings,
                isEnabled: true,
                isBuiltIn: true
            )
        ]
    }

    public static func load(from defaults: UserDefaults = .standard) -> [QuickLookupTool] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([QuickLookupTool].self, from: data),
              !decoded.isEmpty else {
            return defaultTools
        }
        // Ensure settings tile is always present
        if !decoded.contains(where: { $0.kind == .settings }) {
            return decoded + defaultTools.filter { $0.kind == .settings }
        }
        return decoded
    }

    public static func save(_ tools: [QuickLookupTool], to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(tools) else { return }
        defaults.set(data, forKey: storageKey)
    }

    @discardableResult
    public static func reset(in defaults: UserDefaults = .standard) -> [QuickLookupTool] {
        defaults.removeObject(forKey: storageKey)
        return defaultTools
    }

    private static let fallbackSettingsTool = QuickLookupTool(
        id: "builtin.settings",
        titleZh: "引擎设置",
        titleRu: "Сайты",
        subtitleZh: "自定义 6 格工具坞、排序与添加任意网址",
        iconName: "slider.horizontal.3",
        palette: .teal,
        kind: .settings,
        isEnabled: true,
        isBuiltIn: true
    )

    /// Returns the exact 6 tiles rendered directly under the search bar:
    /// up to 5 enabled action tools + the settings tile pinned at slot #6.
    public static func dockTools(from all: [QuickLookupTool]) -> [QuickLookupTool] {
        let enabledActions = all.filter { $0.kind != .settings && $0.isEnabled }
        let slots = Array(enabledActions.prefix(maxActiveActionSlots))
        let settingsTile = all.first(where: { $0.kind == .settings })
            ?? defaultTools.first(where: { $0.kind == .settings })
            ?? fallbackSettingsTool
        return slots + [settingsTile]
    }

    /// Validates and normalizes a user-supplied custom quick-lookup URL template, allowing only
    /// http/https targets with a valid domain host (blocks javascript:, file://, data:, etc.).
    public static func normalizedCustomURLTemplate(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            return nil
        }
        let lower = trimmed.lowercased()
        let candidate: String
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            candidate = trimmed
        } else if trimmed.contains("://") {
            return nil
        } else if let colonIdx = trimmed.firstIndex(of: ":") {
            let beforeColon = String(trimmed[..<colonIdx])
            let afterColon = String(trimmed[trimmed.index(after: colonIdx)...])
            let portPrefix = afterColon.prefix(while: { $0.isNumber })
            let looksLikeHostPort = beforeColon.contains(".") && !portPrefix.isEmpty
            if !looksLikeHostPort {
                return nil
            }
            candidate = "https://" + trimmed
        } else {
            candidate = "https://" + trimmed
        }

        let probe = candidate.replacingOccurrences(of: "{word}", with: "test")
        guard let comps = URLComponents(string: probe),
              let scheme = comps.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              comps.user == nil,
              comps.password == nil,
              let host = comps.host,
              host.contains("."),
              !host.hasPrefix("."),
              !host.hasSuffix(".") else {
            return nil
        }
        return candidate
    }

    public static func isValidCustomURLTemplate(_ raw: String) -> Bool {
        normalizedCustomURLTemplate(raw) != nil
    }

    private static func safeHTTPURL(from raw: String) -> URL? {
        guard let url = URL(string: raw),
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = comps.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              comps.user == nil,
              comps.password == nil,
              let host = comps.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    public static func makeCustomWebTool(
        title: String,
        urlTemplate: String,
        palette: QuickLookupPalette = .ocean
    ) -> QuickLookupTool {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTemplate = normalizedCustomURLTemplate(urlTemplate) ?? urlTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        let home: String? = {
            let probe = cleanTemplate.replacingOccurrences(of: "{word}", with: "")
            guard let comps = URLComponents(string: probe),
                  let scheme = comps.scheme?.lowercased(),
                  (scheme == "http" || scheme == "https"),
                  let host = comps.host, !host.isEmpty else { return nil }
            return "\(scheme)://\(host)/"
        }()
        return QuickLookupTool(
            id: "custom.\(UUID().uuidString.lowercased())",
            titleZh: cleanTitle.isEmpty ? "自定义词典" : cleanTitle,
            titleRu: cleanTitle.isEmpty ? "Словарь" : cleanTitle,
            subtitleZh: cleanTemplate,
            iconName: "safari.fill",
            palette: palette,
            kind: .web,
            urlTemplate: cleanTemplate,
            reverseUrlTemplate: cleanTemplate,
            homeURL: home,
            isEnabled: true,
            isBuiltIn: false
        )
    }

    /// Resolves a launchable HTTP(S) URL for a `.web` tool with automatic RU⇄ZH direction detection.
    public static func resolvedURL(for tool: QuickLookupTool, query: String) -> URL? {
        guard tool.kind == .web else { return nil }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{0301}", with: "") // strip combining stress mark

        if trimmed.isEmpty {
            if let home = tool.homeURL, let url = safeHTTPURL(from: home) {
                return url
            }
            if let tpl = tool.urlTemplate {
                let fallback = tpl.replacingOccurrences(of: "{word}", with: "")
                return safeHTTPURL(from: fallback)
            }
            return nil
        }

        let useReverse = isMostlyCJK(trimmed) && !containsCyrillic(trimmed)
        let template = (useReverse ? tool.reverseUrlTemplate : tool.urlTemplate) ?? tool.urlTemplate ?? ""
        guard !template.isEmpty else { return nil }

        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        let urlString: String
        if template.contains("{word}") {
            urlString = template.replacingOccurrences(of: "{word}", with: encoded)
        } else {
            urlString = template + encoded
        }
        return safeHTTPURL(from: urlString)
    }

    public static func containsCyrillic(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x0400...0x04FF).contains(scalar.value)
        }
    }

    public static func isMostlyCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }
    }
}

// MARK: - Universal Offline Russian Mnemonic Engine

public struct MorphemePiece: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable {
        case prefix
        case root
        case suffix
        case ending

        public var labelZh: String {
            switch self {
            case .prefix: return "前缀"
            case .root: return "词根"
            case .suffix: return "后缀"
            case .ending: return "词尾"
            }
        }

        public var labelRu: String {
            switch self {
            case .prefix: return "Приставка"
            case .root: return "Корень"
            case .suffix: return "Суффикс"
            case .ending: return "Окончание"
            }
        }

        public func label(ru: Bool) -> String {
            ru ? labelRu : labelZh
        }
    }

    public let id: String
    public let text: String
    public let kind: Kind
    public let meaningZh: String

    public init(text: String, kind: Kind, meaningZh: String) {
        self.id = "\(kind.rawValue)-\(text)"
        self.text = text
        self.kind = kind
        self.meaningZh = meaningZh
    }
}

public struct RussianMnemonicCard: Sendable, Equatable {
    public let word: String
    public let gloss: String
    public let pieces: [MorphemePiece]
    public let formulaSummary: String
    public let memoryHook: String
    public let grammarCue: String
    public let practiceTip: String

    public var copyableSummary: String {
        var lines = ["【旁译俄语 · 单词记忆卡】\(word)"]
        if !gloss.isEmpty { lines.append("释义：\(gloss)") }
        if !formulaSummary.isEmpty { lines.append("拆解：\(formulaSummary)") }
        lines.append("记忆法：\(memoryHook)")
        lines.append("用法提示：\(grammarCue)")
        return lines.joined(separator: "\n")
    }
}

public enum RussianMnemonicEngine {
    private static let prefixes: [(String, String)] = [
        ("пере", "重新 / 跨过 / 过度"),
        ("пред", "预先 / 在……之前"),
        ("анти", "反 / 对抗"),
        ("противо", "反对 / 相对"),
        ("пра", "曾 / 远祖 / 原始"),
        ("при", "靠近 / 附带 / 稍微"),
        ("про", "穿过 / 彻底 / 错过"),
        ("под", "在下方 / 靠近 / 暗中"),
        ("над", "在上方 / 超出"),
        ("раз", "分开 / 展开 / 彻底"),
        ("рас", "分开 / 展开（清辅音前）"),
        ("без", "无 / 缺乏"),
        ("бес", "无 / 缺乏（清辅音前）"),
        ("воз", "向上 / 恢复"),
        ("вос", "向上 / 恢复（清辅音前）"),
        ("вы", "向外 / 彻底完成"),
        ("недо", "不足 / 欠缺"),
        ("не", "否定 / 非"),
        ("об", "围绕 / 遍及"),
        ("от", "离开 / 分离 / 回应"),
        ("до", "到达 / 补足"),
        ("за", "开始 / 在后 / 过度"),
        ("на", "向上 / 表面 / 大量"),
        ("по", "稍微 / 开始 / 沿……"),
        ("со", "共同 / 一起"),
        ("у", "离去 / 稳固 / 完成"),
        ("вз", "猛然向上"),
        ("вс", "猛然向上（清辅音前）")
    ]

    private static let suffixes: [(String, String)] = [
        ("ическ", "「……的」关系形容词后缀"),
        ("тельн", "表示性质或倾向的形容词后缀"),
        ("ованн", "被动/完成特征形容词后缀"),
        ("овать", "动词构词后缀（常由外来词/名词派生）"),
        ("евать", "动词构词后缀"),
        ("тель", "施动者（人或工具）"),
        ("ость", "抽象性质名词（恒为阴性）"),
        ("есть", "抽象性质名词（恒为阴性）"),
        ("ени", "动作或结果名词（中性）"),
        ("ани", "动作或结果名词（中性）"),
        ("ств", "状态 / 群体 / 领域名词（中性）"),
        ("ник", "从事者 / 容器 / 场所（阳性）"),
        ("ниц", "女性从事者 / 容器（阴性）"),
        ("ист", "专业人士 / 主义者"),
        ("изм", "主义 / 学说 / 现象"),
        ("очк", "爱称 / 指小后缀"),
        ("ечк", "爱称 / 指小后缀"),
        ("ушк", "亲昵 / 指小后缀"),
        ("юшк", "亲昵 / 指小后缀"),
        ("ск", "所属 / 关系形容词后缀"),
        ("ов", "所属 / 材料形容词后缀"),
        ("ев", "所属 / 材料形容词后缀"),
        ("н", "高频形容词构词后缀"),
        ("к", "指小 / 阴性名词常见后缀")
    ]

    public static func analyze(
        word rawWord: String,
        gloss rawGloss: String? = nil,
        pos explicitPOS: RussianMorphologySynthesizer.InferredPOS? = nil
    ) -> RussianMnemonicCard {
        let stripped = rawWord
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{0301}", with: "")
        let lower = stripped.lowercased()
        let gloss = (rawGloss ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let pos = explicitPOS ?? RussianMorphologySynthesizer.inferPOS(lemma: lower, gloss: gloss, forms: nil)

        var pieces: [MorphemePiece] = []
        var remainder = lower

        // 1. Detect ending
        var endingPiece: MorphemePiece?
        let endingCandidates: [(String, String)] = {
            switch pos {
            case .adjective:
                return [("ий", "阳性形容词尾"), ("ый", "阳性形容词尾"), ("ой", "重读阳性形容词尾"),
                        ("ая", "阴性形容词尾"), ("яя", "软阴性形容词尾"),
                        ("ое", "中性形容词尾"), ("ее", "软中性形容词尾"),
                        ("ые", "复数形容词尾"), ("ие", "复数形容词尾")]
            case .verb:
                return [("ться", "反身动词不定式"), ("тись", "反身动词不定式"),
                        ("ть", "动词不定式词尾"), ("ти", "动词不定式词尾"), ("чь", "动词不定式词尾")]
            case .noun:
                return [("ия", "阴性名词词尾（二/三/六格为 -ии）"), ("ие", "中性名词词尾（六格为 -ии）"),
                        ("а", "阴性名词常见词尾"), ("я", "软阴性名词词尾"),
                        ("о", "中性名词词尾"), ("е", "中性名词词尾"),
                        ("ь", "软音符号词尾（需记阴阳性）"), ("й", "阳性名词词尾")]
            case .adverb:
                return [("о", "由形容词派生的副词尾"), ("е", "副词尾"), ("и", "方式副词尾")]
            default:
                return []
            }
        }()

        for (end, desc) in endingCandidates where remainder.count > end.count + 2 && remainder.hasSuffix(end) {
            endingPiece = MorphemePiece(text: "-\(end)", kind: .ending, meaningZh: desc)
            remainder = String(remainder.dropLast(end.count))
            break
        }

        // 2. Detect prefix (only when remaining stem stays >= 3 chars)
        var prefixPiece: MorphemePiece?
        for (pre, desc) in prefixes where remainder.count >= pre.count + 3 && remainder.hasPrefix(pre) {
            prefixPiece = MorphemePiece(text: "\(pre)-", kind: .prefix, meaningZh: desc)
            remainder = String(remainder.dropFirst(pre.count))
            break
        }

        // 3. Detect suffix (only when root stays >= 2 chars)
        var suffixPiece: MorphemePiece?
        for (suf, desc) in suffixes where remainder.count >= suf.count + 2 && remainder.hasSuffix(suf) {
            suffixPiece = MorphemePiece(text: "-\(suf)-", kind: .suffix, meaningZh: desc)
            remainder = String(remainder.dropLast(suf.count))
            break
        }

        if let p = prefixPiece { pieces.append(p) }
        if !remainder.isEmpty {
            pieces.append(MorphemePiece(text: remainder, kind: .root, meaningZh: "核心词根（承载本词核心语义）"))
        }
        if let s = suffixPiece { pieces.append(s) }
        if let e = endingPiece { pieces.append(e) }

        let formula = pieces.map(\.text).joined(separator: " + ")

        let memoryHook: String = {
            if let p = prefixPiece, let s = suffixPiece {
                return "拆解记忆：前缀「\(p.text)」（\(p.meaningZh)）+ 核心词根「\(remainder)」+ 后缀「\(s.text)」（\(s.meaningZh)），把长词切成 3 块记，比死背字母快 3 倍。"
            } else if let p = prefixPiece {
                return "前缀锚点：先抓住前缀「\(p.text)」表示「\(p.meaningZh)」，再叠加词根「\(remainder)」，顺着画面直接推导出「\(gloss.isEmpty ? stripped : gloss)」。"
            } else if let s = suffixPiece {
                return "后缀归类：词根「\(remainder)」+ 后缀「\(s.text)」（\(s.meaningZh)），以后遇到同后缀词可以直接批量串联记忆。"
            } else {
                return "核心词根词：「\(stripped)」本身就是高频短词根，建议结合重音位置大声跟读 3 遍，再配一个短句直接锁进长期记忆。"
            }
        }()

        let grammarCue: String = {
            switch pos {
            case .noun:
                if lower.hasSuffix("а") || lower.hasSuffix("я") {
                    return "阴性名词特征明显，修饰它时形容词统一用阴性（-ая/-яя），四格直接变 -у/-ю。"
                } else if lower.hasSuffix("о") || lower.hasSuffix("е") {
                    return "中性名词：单数一格与四格同形，复数一格常变 -а/-я。"
                } else {
                    return "记名词时务必同步记「性 + 单数二格 + 复数一格」，遇到介词搭配才不会卡壳。"
                }
            case .adjective:
                return "形容词需随被修饰名词的性、数、格同步变化；先熟记「阳性 -ий/-ый、阴性 -ая、中性 -ое、复数 -ые/-ие」四格主干。"
            case .verb:
                return "记动词必抓三件套：「体（未完成体/完成体）+ я / ты / они 变位 + 支配第几格」。"
            case .adverb:
                return "副词不发生变格变位，直接放动词前后修饰动作，属于最容易立刻造句拿分的词类。"
            default:
                return "建议搭配「变格变位」与「大BKRS」核对真实语境例句，优先记固定词组而非孤立单字。"
            }
        }()

        let practiceTip = "30 秒速记动作：① 点朗读跟读重音 2 遍 → ② 默念拆解公式「\(formula.isEmpty ? stripped : formula)」→ ③ 用它口头造一个 3 词小短语。"

        return RussianMnemonicCard(
            word: stripped,
            gloss: gloss,
            pieces: pieces,
            formulaSummary: formula,
            memoryHook: memoryHook,
            grammarCue: grammarCue,
            practiceTip: practiceTip
        )
    }
}
