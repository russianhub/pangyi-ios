import Foundation

/// Standard Russian ЙЦУКЕН (JCUKEN) touch-typing finger zones.
public enum RussianKeyFinger: String, CaseIterable, Sendable, Equatable {
    case leftPinky
    case leftRing
    case leftMiddle
    case leftIndex
    case rightIndex
    case rightMiddle
    case rightRing
    case rightPinky
    case thumb

    public func label(ru: Bool) -> String {
        switch self {
        case .leftPinky: return ru ? "Левый мизинец" : "左手小指"
        case .leftRing: return ru ? "Левый безымянный" : "左手无名指"
        case .leftMiddle: return ru ? "Левый средний" : "左手中指"
        case .leftIndex: return ru ? "Левый указательный" : "左手食指"
        case .rightIndex: return ru ? "Правый указательный" : "右手食指"
        case .rightMiddle: return ru ? "Правый средний" : "右手中指"
        case .rightRing: return ru ? "Правый безымянный" : "右手无名指"
        case .rightPinky: return ru ? "Правый мизинец" : "右手小指"
        case .thumb: return ru ? "Большой палец (пробел)" : "大拇指（空格）"
        }
    }
}

public struct RussianTypingPrompt: Identifiable, Hashable, Sendable {
    public let id: String
    public let russian: String
    public let stressed: String
    public let chinese: String
    public let hint: String?

    public init(id: String, russian: String, stressed: String, chinese: String, hint: String? = nil) {
        self.id = id
        self.russian = russian
        self.stressed = stressed
        self.chinese = chinese
        self.hint = hint
    }
}

public struct RussianTypingStage: Identifiable, Hashable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let badgeZh: String
    public let badgeRu: String
    public let subtitleZh: String
    public let subtitleRu: String
    public let prompts: [RussianTypingPrompt]

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
    public func badge(ru: Bool) -> String { ru ? badgeRu : badgeZh }
    public func subtitle(ru: Bool) -> String { ru ? subtitleRu : subtitleZh }
}

public struct RussianTypingTier: Equatable, Sendable {
    public let titleZh: String
    public let titleRu: String
    public let symbol: String
    public let wpm: Int

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
}

public enum RussianTypingCurriculum {
    /// Complete 4-row Russian ЙЦУКЕН keyboard layout including ё and ъ.
    public static let keyboardRows: [[String]] = [
        ["й", "ц", "у", "к", "е", "н", "г", "ш", "щ", "з", "х", "ъ"],
        ["ф", "ы", "в", "а", "п", "р", "о", "л", "д", "ж", "э", "ё"],
        ["я", "ч", "с", "м", "и", "т", "ь", "б", "ю", ".", ",", "?"]
    ]

    /// Standard ЙЦУКЕН finger assignment for every Cyrillic letter and common punctuation.
    public static func finger(for key: String) -> RussianKeyFinger {
        let lower = key.lowercased()
        switch lower {
        case " ", "пробел":
            return .thumb
        case "й", "ф", "я", "ё":
            return .leftPinky
        case "ц", "ы", "ч":
            return .leftRing
        case "у", "в", "с":
            return .leftMiddle
        case "к", "е", "а", "п", "м", "и":
            return .leftIndex
        case "н", "г", "р", "о", "т", "ь":
            return .rightIndex
        case "ш", "л", "б":
            return .rightMiddle
        case "щ", "д", "ю":
            return .rightRing
        default:
            // з, х, ъ, ж, э, punctuation
            return .rightPinky
        }
    }

    /// Computes WPM (words per minute, standard 5 chars = 1 word) and mastery tier from CPM.
    public static func tier(forCPM cpm: Int) -> RussianTypingTier {
        let wpm = max(0, Int((Double(cpm) / 5.0).rounded()))
        switch cpm {
        case 200...:
            return RussianTypingTier(titleZh: "键指如飞 · 俄语大师", titleRu: "Мастер печати", symbol: "bolt.fill", wpm: wpm)
        case 130..<200:
            return RussianTypingTier(titleZh: "流畅盲打 · 俄语快手", titleRu: "Уверенный ритм", symbol: "flame.fill", wpm: wpm)
        case 70..<130:
            return RussianTypingTier(titleZh: "稳步提速 · 熟练上手", titleRu: "Хороший темп", symbol: "gauge.with.needle.fill", wpm: wpm)
        default:
            return RussianTypingTier(titleZh: "新手起步 · 熟悉键位", titleRu: "Разминка пальцев", symbol: "keyboard", wpm: wpm)
        }
    }

    /// Returns the next expected lowercase key to highlight on the keyboard, or nil if complete.
    public static func nextExpectedKey(target: String, typed: String) -> String? {
        let tChars = Array(target.lowercased())
        let uChars = Array(typed.lowercased())
        var prefix = 0
        while prefix < tChars.count && prefix < uChars.count && tChars[prefix] == uChars[prefix] {
            prefix += 1
        }
        guard prefix < tChars.count else { return nil }
        return String(tChars[prefix])
    }

    public static let stages: [RussianTypingStage] = [
        RussianTypingStage(
            id: "stage-home-row",
            titleZh: "第1关 · 中排基准键",
            titleRu: "Этап 1 · Базовый ряд",
            badgeZh: "ФЫВА — ОЛДЖ",
            badgeRu: "ФЫВА — ОЛДЖ",
            subtitleZh: "先练熟左右手基准定位键，养成不低头看键盘的肌肉记忆。",
            subtitleRu: "Закрепляем базовую позицию пальцев на среднем ряду.",
            prompts: [
                .init(id: "hr-1", russian: "вода", stressed: "вода\u{0301}", chinese: "水", hint: "中排：в-о-д-а"),
                .init(id: "hr-2", russian: "пара", stressed: "па\u{0301}ра", chinese: "一对；一节课", hint: "中排：п-а-р-а"),
                .init(id: "hr-3", russian: "лапа", stressed: "ла\u{0301}па", chinese: "爪子", hint: "中排：л-а-п-а"),
                .init(id: "hr-4", russian: "жара", stressed: "жара\u{0301}", chinese: "酷热，炎热", hint: "中排：ж-а-р-а"),
                .init(id: "hr-5", russian: "двор", stressed: "двор", chinese: "院子", hint: "中排：д-в-о-р"),
                .init(id: "hr-6", russian: "фара", stressed: "фа\u{0301}ра", chinese: "车前灯", hint: "中排：ф-а-р-а"),
                .init(id: "hr-7", russian: "долг", stressed: "долг", chinese: "责任；债务", hint: "中排+食指 г"),
                .init(id: "hr-8", russian: "правда", stressed: "пра\u{0301}вда", chinese: "真相，真的", hint: "纯中排高频词")
            ]
        ),
        RussianTypingStage(
            id: "stage-a1-core",
            titleZh: "第2关 · 高频基础词",
            titleRu: "Этап 2 · Базовые слова A1",
            badgeZh: "A1 常用",
            badgeRu: "A1 База",
            subtitleZh: "覆盖日常打招呼、生活与城市核心词汇，打通全键盘三排键位。",
            subtitleRu: "Самые частые слова на все три ряда клавиатуры.",
            prompts: [
                .init(id: "a1-1", russian: "привет", stressed: "приве\u{0301}т", chinese: "你好"),
                .init(id: "a1-2", russian: "спасибо", stressed: "спаси\u{0301}бо", chinese: "谢谢"),
                .init(id: "a1-3", russian: "хорошо", stressed: "хорошо\u{0301}", chinese: "好的，不错"),
                .init(id: "a1-4", russian: "москва", stressed: "москва\u{0301}", chinese: "莫斯科"),
                .init(id: "a1-5", russian: "книга", stressed: "кни\u{0301}га", chinese: "书"),
                .init(id: "a1-6", russian: "время", stressed: "вре\u{0301}мя", chinese: "时间"),
                .init(id: "a1-7", russian: "сегодня", stressed: "сего\u{0301}дня", chinese: "今天"),
                .init(id: "a1-8", russian: "работа", stressed: "рабо\u{0301}та", chinese: "工作"),
                .init(id: "a1-9", russian: "погода", stressed: "пого\u{0301}да", chinese: "天气"),
                .init(id: "a1-10", russian: "россия", stressed: "росси\u{0301}я", chinese: "俄罗斯")
            ]
        ),
        RussianTypingStage(
            id: "stage-exam-core",
            titleZh: "第3关 · 高考与专四长词",
            titleRu: "Этап 3 · Слова для экзаменов",
            badgeZh: "备考提速",
            badgeRu: "Экзамены",
            subtitleZh: "专攻俄语多音节核心高频词，训练长词连贯节奏与 ь/ъ/ё/щ 难键。",
            subtitleRu: "Длинные слова с мягким и твёрдым знаками, ё и щ.",
            prompts: [
                .init(id: "ex-1", russian: "университет", stressed: "университе\u{0301}т", chinese: "大学"),
                .init(id: "ex-2", russian: "библиотека", stressed: "библиоте\u{0301}ка", chinese: "图书馆"),
                .init(id: "ex-3", russian: "путешествие", stressed: "путеше\u{0301}ствие", chinese: "旅行"),
                .init(id: "ex-4", russian: "образование", stressed: "образова\u{0301}ние", chinese: "教育"),
                .init(id: "ex-5", russian: "государство", stressed: "госуда\u{0301}рство", chinese: "国家"),
                .init(id: "ex-6", russian: "обязательно", stressed: "обяза\u{0301}тельно", chinese: "一定，务必"),
                .init(id: "ex-7", russian: "впечатление", stressed: "впечатле\u{0301}ние", chinese: "印象"),
                .init(id: "ex-8", russian: "объявление", stressed: "объявле\u{0301}ние", chinese: "公告，启事", hint: "含硬音符号 ъ"),
                .init(id: "ex-9", russian: "общежитие", stressed: "общежи\u{0301}тие", chinese: "宿舍", hint: "含 щ"),
                .init(id: "ex-10", russian: "самолёт", stressed: "самолёт", chinese: "飞机", hint: "含 ё")
            ]
        ),
        RussianTypingStage(
            id: "stage-phrases",
            titleZh: "第4关 · 日常对话短句",
            titleRu: "Этап 4 · Разговорные фразы",
            badgeZh: "空格+标点",
            badgeRu: "Фразы",
            subtitleZh: "加入空格与常用标点，练出自然流畅的聊天与写作输入节奏。",
            subtitleRu: "Короткие предложения с пробелами и пунктуацией.",
            prompts: [
                .init(id: "ph-1", russian: "привет, как дела?", stressed: "приве\u{0301}т, как дела\u{0301}?", chinese: "你好，近来怎么样？"),
                .init(id: "ph-2", russian: "я изучаю русский язык.", stressed: "я изуча\u{0301}ю ру\u{0301}сский язы\u{0301}к.", chinese: "我在学习俄语。"),
                .init(id: "ph-3", russian: "сегодня хорошая погода.", stressed: "сего\u{0301}дня хоро\u{0301}шая пого\u{0301}да.", chinese: "今天天气真好。"),
                .init(id: "ph-4", russian: "где находится метро?", stressed: "где нахо\u{0301}дится метро\u{0301}?", chinese: "地铁站在哪里？"),
                .init(id: "ph-5", russian: "спасибо за помощь.", stressed: "спаси\u{0301}бо за по\u{0301}мощь.", chinese: "感谢你的帮助。"),
                .init(id: "ph-6", russian: "мне очень нравится москва.", stressed: "мне о\u{0301}чень нра\u{0301}вится москва\u{0301}.", chinese: "我非常喜欢莫斯科。")
            ]
        ),
        RussianTypingStage(
            id: "stage-sprint",
            titleZh: "第5关 · 极速长句冲刺",
            titleRu: "Этап 5 · Скоростной спринт",
            badgeZh: "高手进阶",
            badgeRu: "Спринт",
            subtitleZh: "地道文化与新闻风格完整长句，冲击 150+ 字/分钟的盲打极限。",
            subtitleRu: "Длинные предложения для рекорда скорости печати.",
            prompts: [
                .init(
                    id: "sp-1",
                    russian: "озеро байкал находится в сибири и хранит чистую воду.",
                    stressed: "о\u{0301}зеро байка\u{0301}л нахо\u{0301}дится в сиби\u{0301}ри и храни\u{0301}т чи\u{0301}стую во\u{0301}ду.",
                    chinese: "贝加尔湖位于西伯利亚，蕴藏着清澈的湖水。"
                ),
                .init(
                    id: "sp-2",
                    russian: "каждый день я читаю новые тексты и повторяю слова.",
                    stressed: "ка\u{0301}ждый день я чита\u{0301}ю но\u{0301}вые те\u{0301}ксты и повторя\u{0301}ю слова\u{0301}.",
                    chinese: "我每天都阅读新课文并复习单词。"
                ),
                .init(
                    id: "sp-3",
                    russian: "в центре москвы расположена красная площадь и кремль.",
                    stressed: "в це\u{0301}нтре москвы\u{0301} располо\u{0301}жена кра\u{0301}сная пло\u{0301}щадь и кремль.",
                    chinese: "莫斯科市中心坐落着红场与克里姆林宫。"
                ),
                .init(
                    id: "sp-4",
                    russian: "быстрая печать помогает уверенно писать письма и эссе.",
                    stressed: "бы\u{0301}страя печа\u{0301}ть помога\u{0301}ет уве\u{0301}ренно писа\u{0301}ть пи\u{0301}сьма и эссе\u{0301}.",
                    chinese: "快速打字能帮助你自信地撰写信件和作文。"
                )
            ]
        )
    ]
}
