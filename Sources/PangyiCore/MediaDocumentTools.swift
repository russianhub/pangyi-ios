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
                ("多少钱", "请问这个怎么卖", "购物场景地道化：「多少钱」→「请问这个怎么卖」", "Естественный вопрос о цене в магазине")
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
                ("Я хочу", "Мне бы хотелось", "委婉表达意愿：「Я хочу」→「Мне бы хотелось」", "Более мягкая форма желания «Мне бы хотелось»")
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
}

public enum MediaDurationPolicy {
    public static let maxSeconds: Double = 60.0

    public static func isAllowed(durationSeconds: Double) -> Bool {
        durationSeconds.isFinite && durationSeconds > 0 && durationSeconds <= maxSeconds
    }
}
