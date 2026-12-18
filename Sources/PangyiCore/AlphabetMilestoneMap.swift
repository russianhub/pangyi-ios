import Foundation

public struct AlphabetMilestoneStage: Identifiable, Hashable, Sendable {
    public let id: String
    public let order: Int
    public let titleZh: String
    public let titleRu: String
    public let subtitleZh: String
    public let subtitleRu: String
    public let letters: [String]
    public let tipZh: String

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
    public func subtitle(ru: Bool) -> String { ru ? subtitleRu : subtitleZh }
}

/// Progressive 5-stage beginner roadmap partitioning all 33 Russian Cyrillic letters
/// (including the famous "false friend" Latin-lookalike trap stage) plus tracing guidelines.
public enum AlphabetMilestoneMap {
    public static let stages: [AlphabetMilestoneStage] = [
        .init(
            id: "ms-1-vowels",
            order: 1,
            titleZh: "第1关 · 10 大元音家族",
            titleRu: "Этап 1 · 10 гласных",
            subtitleZh: "硬元音与软元音两两成对，是掌握俄语重音和拼读的基石。",
            subtitleRu: "Парные твёрдые и мягкие гласные — основа ударения.",
            letters: ["А", "Я", "О", "Ё", "У", "Ю", "Э", "Е", "Ы", "И"],
            tipZh: "记住 5 组对应关系：А–Я、О–Ё、У–Ю、Э–Е、Ы–И；其中 Ё 永远重读！"
        ),
        .init(
            id: "ms-2-false-friends",
            order: 2,
            titleZh: "第2关 · 长相相似的“真假朋友”",
            titleRu: "Этап 2 · Ложные друзья",
            subtitleZh: "专治英语思维读错：В 读 /v/、Н 读 /n/、Р 读大舌音 /r/、С 读 /s/、Х 读 /x/。",
            subtitleRu: "Буквы, похожие на латиницу, но звучащие иначе.",
            letters: ["К", "М", "Т", "В", "Н", "Р", "С", "Х"],
            tipZh: "重点防踩坑：РЕСТОРАН 读作“列斯托兰（餐厅）”，不是“佩斯托兰”！"
        ),
        .init(
            id: "ms-3-voiced-voiceless",
            order: 3,
            titleZh: "第3关 · 浊清成对辅音",
            titleRu: "Этап 3 · Звонкие и глухие",
            subtitleZh: "成对记忆 Б/П、Д/Т、Г/К、З/С、В/Ф，轻松攻克词尾清化规则。",
            subtitleRu: "Парные согласные для правильного оглушения.",
            letters: ["Б", "П", "Д", "Г", "Ф", "З"],
            tipZh: "浊辅音在词尾会清化为对应的清辅音，如 друг 读作 /druk/。"
        ),
        .init(
            id: "ms-4-cyrillic-stars",
            order: 4,
            titleZh: "第4关 · 独具特色的西里尔字母",
            titleRu: "Этап 4 · Уникальные буквы",
            subtitleZh: "俄语最具辨识度的 7 个辅音，练熟嘶音与舌尖颤音。",
            subtitleRu: "Характерные согласные русского алфавита.",
            letters: ["Л", "Й", "Ж", "Ш", "Щ", "Ч", "Ц"],
            tipZh: "Ж、Ш、Ц 永远发硬音；Ч、Щ、Й 永远发软音，不受后面元音影响。"
        ),
        .init(
            id: "ms-5-signs",
            order: 5,
            titleZh: "第5关 · 软硬音符号",
            titleRu: "Этап 5 · Знаки Ь и Ъ",
            subtitleZh: "本身不发音，但决定前面辅音是否软化以及是否分音。",
            subtitleRu: "Не имеют звука, но меняют мягкость и разделение.",
            letters: ["Ь", "Ъ"],
            tipZh: "Ь（软音符号）让前面辅音变软，如 мать；Ъ（硬音符号）起隔音作用，如 объект。"
        )
    ]

    /// All 33 uppercase Russian letters represented across the 5 stages.
    public static var allCoveredLetters: Set<String> {
        Set(stages.flatMap(\.letters))
    }

    /// Computes completion count for a stage given mastered uppercase letters.
    public static func masteredCount(in stage: AlphabetMilestoneStage, masteredUppercases: Set<String>) -> Int {
        stage.letters.filter { masteredUppercases.contains($0) }.count
    }
}
