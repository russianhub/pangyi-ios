import Foundation

public struct AlternativeRewrite: Equatable, Sendable {
    public let literal: String
    public let idiomatic: String
    public let appliedRulesZh: [String]
    public let appliedRulesRu: [String]

    public func rules(ru: Bool) -> [String] { ru ? appliedRulesRu : appliedRulesZh }
}

/// 本地规则译文对照生成器：仅基于可解释的词句替换与语气规则生成意译参考，不调用任何额外模型
public enum TranslationAlternativesEngine {
    public static func generate(source: String, literal: String, target: Language) -> AlternativeRewrite {
        let base = literal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else {
            return AlternativeRewrite(literal: "", idiomatic: "", appliedRulesZh: [], appliedRulesRu: [])
        }

        var idiomatic = base
        var rulesZh: [String] = []
        var rulesRu: [String] = []

        if target == .chinese {
            let replacements: [(String, String, String, String)] = [
                ("请给我", "麻烦帮我拿一下", "口语柔化：「请给我」→「麻烦帮我拿一下」", "Смягчение просьбы на китайском"),
                ("我需要", "我这边需要", "自然口语衔接：「我需要」→「我这边需要」", "Естественный разговорный оборот"),
                ("非常感谢", "太谢谢您了", "礼貌口语化：「非常感谢」→「太谢谢您了」", "Разговорная вежливая благодарность"),
                ("你好", "您好", "尊称语气调整：「你好」→「您好」", "Вежливая форма обращения"),
                ("多少钱", "请问这个怎么卖", "购物场景地道化：「多少钱」→「请问这个怎么卖」", "Естественный вопрос о цене в магазине"),
                ("对不起", "不好意思，打扰一下", "口语缓和：「对不起」→「不好意思，打扰一下」", "Мягкая разговорная форма извинения"),
                ("我不知道", "这个我不太清楚", "委婉表达：「我不知道」→「这个我不太清楚」", "Вежливый способ сказать «не знаю»"),
                ("没关系", "不要紧，没关系的", "语气亲切化：「没关系」→「不要紧，没关系的」", "Дружелюбный ответ на извинение"),
                ("可以吗", "请问方便吗", "礼貌征询：「可以吗」→「请问方便吗」", "Вежливый запрос разрешения")
            ]
            for (from, to, rZh, rRu) in replacements where idiomatic.contains(from) {
                idiomatic = idiomatic.replacingOccurrences(of: from, with: to)
                rulesZh.append(rZh)
                rulesRu.append(rRu)
            }
            if rulesZh.isEmpty {
                if !idiomatic.hasSuffix("。") && !idiomatic.hasSuffix("？") && !idiomatic.hasSuffix("！") {
                    idiomatic += "。"
                }
                rulesZh.append("已按中文自然标点与语序保留通顺表达（纯本地规则，未调用额外模型）。")
                rulesRu.append("Сохранена естественная формулировка по локальным правилам без новой модели.")
            }
        } else {
            let replacements: [(String, String, String, String)] = [
                ("Дай мне", "Передайте, пожалуйста,", "礼貌请求改写：命令式「Дай мне」→ 敬语「Передайте, пожалуйста,」", "Вежливая просьба вместо прямого императива"),
                ("Привет", "Здравствуйте", "正式场合敬称：「Привет」→「Здравствуйте」", "Переход к вежливому обращению на «вы»"),
                ("Спасибо", "Большое спасибо", "加强致谢语气：「Спасибо」→「Большое спасибо」", "Усиление вежливой благодарности"),
                ("Я хочу", "Мне бы хотелось", "委婉表达意愿：「Я хочу」→「Мне бы хотелось」", "Более мягкая форма желания «Мне бы хотелось»"),
                ("Скажи мне", "Подскажите, пожалуйста,", "礼貌询问改写：「Скажи мне」→「Подскажите, пожалуйста,」", "Вежливая форма вопроса на «вы»"),
                ("Я не знаю", "К сожалению, я не в курсе", "委婉答复：「Я не знаю」→「К сожалению, я не в курсе」", "Дипломатичный вариант ответа «не знаю»"),
                ("Извини", "Извините, пожалуйста", "正式致歉：「Извини」→「Извините, пожалуйста」", "Вежливое обращение при извинении"),
                ("Можно?", "Разрешите, пожалуйста?", "书面礼貌征询：「Можно?」→「Разрешите, пожалуйста?」", "Официально-вежливая просьба")
            ]
            for (from, to, rZh, rRu) in replacements where idiomatic.contains(from) {
                idiomatic = idiomatic.replacingOccurrences(of: from, with: to)
                rulesZh.append(rZh)
                rulesRu.append(rRu)
            }
            if rulesZh.isEmpty {
                rulesZh.append("当前句式已较自然，保留标准俄语表达（纯本地规则，未调用额外模型）。")
                rulesRu.append("Фраза уже звучит естественно; применены только локальные правила.")
            }
        }

        return AlternativeRewrite(
            literal: base,
            idiomatic: idiomatic,
            appliedRulesZh: rulesZh,
            appliedRulesRu: rulesRu
        )
    }
}

public enum DocumentTextChunker {
    public static let maxTranslateScalars = 280

    public static func splitForConfirmation(_ text: String, maxScalars: Int = maxTranslateScalars) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return [] }
        let limit = max(40, maxScalars)
        var chunks: [String] = []
        var current = ""

        for paragraph in normalized.components(separatedBy: "\n") {
            let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if current.unicodeScalars.count + trimmed.unicodeScalars.count + 1 <= limit {
                current = current.isEmpty ? trimmed : (current + "\n" + trimmed)
            } else {
                if !current.isEmpty { chunks.append(current) }
                var remaining = trimmed
                while remaining.unicodeScalars.count > limit {
                    let endIdx = remaining.unicodeScalars.index(remaining.unicodeScalars.startIndex, offsetBy: limit)
                    chunks.append(String(remaining.unicodeScalars[..<endIdx]))
                    remaining = String(remaining.unicodeScalars[endIdx...])
                }
                current = remaining
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    /// 清理拍照 OCR 中的多余单行换行与连续空格
    public static func cleanupOCRText(_ raw: String) -> String {
        let unified = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let paragraphs = unified.components(separatedBy: "\n\n")
        let cleaned = paragraphs.compactMap { para -> String? in
            let joined = para
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            return joined.isEmpty ? nil : joined
        }
        return cleaned.joined(separator: "\n\n")
    }

    /// 按句末标点切分句子，供转写与文档逐句朗读/收藏
    public static func splitSentences(_ text: String) -> [String] {
        let cleaned = cleanupOCRText(text)
        guard !cleaned.isEmpty else { return [] }
        var result: [String] = []
        var buffer = ""
        for ch in cleaned {
            buffer.append(ch)
            if ".!?。！？\n".contains(ch) {
                let s = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { result.append(s) }
                buffer = ""
            }
        }
        let tail = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { result.append(tail) }
        return result
    }
}

public enum MediaDurationPolicy {
    public static let maxSeconds: Double = 60.0

    public static func isAllowed(durationSeconds: Double) -> Bool {
        durationSeconds.isFinite && durationSeconds > 0 && durationSeconds <= maxSeconds
    }
}

// MARK: - Device-Only Captured Text Persistence (Text Only, Zero Media/Image/Document Bytes)

public enum PhotoOCRTextStore {
    public static let storageKey = "pangyi.media.photoOCR.lastText.v1"

    public static func load(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: storageKey) ?? ""
    }

    public static func save(_ text: String, defaults: UserDefaults = .standard) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: storageKey)
        } else {
            defaults.set(text, forKey: storageKey)
        }
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public enum DocumentDraftTextStore {
    public static let storageKey = "pangyi.media.document.lastConfirmedText.v1"

    public static func load(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: storageKey) ?? ""
    }

    public static func save(_ text: String, defaults: UserDefaults = .standard) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: storageKey)
        } else {
            defaults.set(text, forKey: storageKey)
        }
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public enum MediaTranscriptionTextStore {
    public static let storageKey = "pangyi.media.transcription.lastConfirmedText.v1"

    public static func load(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: storageKey) ?? ""
    }

    public static func save(_ text: String, defaults: UserDefaults = .standard) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: storageKey)
        } else {
            defaults.set(text, forKey: storageKey)
        }
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public enum MediaLocalTextCleaner {
    public static func hasAnyCapturedText(defaults: UserDefaults = .standard) -> Bool {
        !PhotoOCRTextStore.load(defaults: defaults).isEmpty
            || !DocumentDraftTextStore.load(defaults: defaults).isEmpty
            || !MediaTranscriptionTextStore.load(defaults: defaults).isEmpty
    }

    public static func clearAllCapturedTexts(defaults: UserDefaults = .standard) {
        PhotoOCRTextStore.clear(defaults: defaults)
        DocumentDraftTextStore.clear(defaults: defaults)
        MediaTranscriptionTextStore.clear(defaults: defaults)
    }
}

// MARK: - Device-Only Voice Conversation Recent 10 Bilingual History

public struct VoiceConversationEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let russianText: String
    public let chineseText: String
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        russianText: String,
        chineseText: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.russianText = russianText
        self.chineseText = chineseText
        self.createdAt = createdAt
    }
}

public enum VoiceConversationHistoryStore {
    public static let storageKey = "pangyi.media.voiceConversation.recent10.v1"
    public static let maxCount = 10

    public static func load(defaults: UserDefaults = .standard) -> [VoiceConversationEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([VoiceConversationEntry].self, from: data) else {
            return []
        }
        return decoded
    }

    @discardableResult
    public static func record(
        russianText: String,
        chineseText: String,
        at date: Date = Date(),
        defaults: UserDefaults = .standard
    ) -> [VoiceConversationEntry] {
        let ruTrimmed = russianText.trimmingCharacters(in: .whitespacesAndNewlines)
        let zhTrimmed = chineseText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ruTrimmed.isEmpty || !zhTrimmed.isEmpty else { return load(defaults: defaults) }
        var list = load(defaults: defaults)
        list.insert(VoiceConversationEntry(russianText: ruTrimmed, chineseText: zhTrimmed, createdAt: date), at: 0)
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

// MARK: - Device-Only Document Confirmed Chunk Index, Transcription Language & Voice Single Delete

public enum DocumentConfirmedIndexStore {
    public static let storageKey = "pangyi.media.document.lastConfirmedIndex.v1"

    public static func load(defaults: UserDefaults = .standard) -> Int? {
        guard let raw = defaults.object(forKey: storageKey) else { return nil }
        if let i = raw as? Int { return max(0, i) }
        if let n = raw as? NSNumber { return max(0, n.intValue) }
        return nil
    }

    public static func save(index: Int, defaults: UserDefaults = .standard) {
        defaults.set(max(0, index), forKey: storageKey)
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public enum MediaTranscriptionLanguageStore {
    public static let storageKey = "pangyi.media.transcription.lastLanguage.v1"

    public static func loadRaw(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func saveRaw(_ raw: String, defaults: UserDefaults = .standard) {
        defaults.set(raw, forKey: storageKey)
    }
}

public extension VoiceConversationHistoryStore {
    @discardableResult
    public static func delete(id: String, defaults: UserDefaults = .standard) -> [VoiceConversationEntry] {
        var list = load(defaults: defaults)
        list.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: storageKey)
        }
        return list
    }
}
