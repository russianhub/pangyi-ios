import Foundation

public enum LexemeRelationType: String, Codable, Equatable, Sendable {
    case derived      // 派生词（如 приветик ← привет）
    case synonym      // 近义词
    case antonym      // 反义词
    case rootFamily   // 同根词
    case expression   // 相关表达

    public func label(ru: Bool) -> String {
        switch self {
        case .derived: return ru ? "Производное" : "派生词"
        case .synonym: return ru ? "Синоним" : "近义词"
        case .antonym: return ru ? "Антоним" : "反义词"
        case .rootFamily: return ru ? "Однокоренное" : "同根词"
        case .expression: return ru ? "Выражение" : "相关表达"
        }
    }
}

public struct LexemeExample: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let russian: String
    public let chinese: String

    public init(id: String? = nil, russian: String, chinese: String) {
        self.id = id ?? russian
        self.russian = russian
        self.chinese = chinese
    }
}

public struct LexemeSense: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let partOfSpeechZh: String
    public let glossZh: String
    public let register: String?      // 如：口语 / 正式 / 通用 / 书面
    public let scene: String?         // 使用场景
    public let grammarNote: String?   // 必要语法说明
    public let examples: [LexemeExample]

    public init(
        id: String,
        partOfSpeechZh: String,
        glossZh: String,
        register: String? = nil,
        scene: String? = nil,
        grammarNote: String? = nil,
        examples: [LexemeExample] = []
    ) {
        self.id = id
        self.partOfSpeechZh = partOfSpeechZh
        self.glossZh = glossZh
        self.register = register
        self.scene = scene
        self.grammarNote = grammarNote
        self.examples = examples
    }
}

public struct LexemeCaseRow: Codable, Equatable, Sendable, Identifiable {
    public var id: String { caseName }
    public let caseName: String
    public let singular: String
    public let plural: String

    public init(caseName: String, singular: String, plural: String) {
        self.caseName = caseName
        self.singular = singular
        self.plural = plural
    }
}

public struct LexemeGrammar: Codable, Equatable, Sendable {
    public let summaryTag: String             // 如：阳性 · 非动物 / 未完成体 · 定向运动
    public let gender: String?                // 阳性 / 阴性 / 中性
    public let animacy: String?               // 动物 / 非动物
    public let nounCases: [LexemeCaseRow]?
    public let irregularNote: String?

    public let aspect: String?                // 未完成体 / 完成体
    public let aspectPair: String?            // 对应体
    public let transitivity: String?          // 及物 / 不及物
    public let reflexive: Bool?
    public let governance: String?            // 支配关系
    public let verbConjugation: [WordForm]?   // 现在时 / 简单将来时人称变位
    public let pastForms: String?             // 过去时
    public let imperative: String?            // 命令式

    public let adjectiveForms: [WordForm]?    // 阴阳中复 + 短尾/比较级
    public let usageRule: String?             // 前置词/谓语副词规则

    public init(
        summaryTag: String,
        gender: String? = nil,
        animacy: String? = nil,
        nounCases: [LexemeCaseRow]? = nil,
        irregularNote: String? = nil,
        aspect: String? = nil,
        aspectPair: String? = nil,
        transitivity: String? = nil,
        reflexive: Bool? = nil,
        governance: String? = nil,
        verbConjugation: [WordForm]? = nil,
        pastForms: String? = nil,
        imperative: String? = nil,
        adjectiveForms: [WordForm]? = nil,
        usageRule: String? = nil
    ) {
        self.summaryTag = summaryTag
        self.gender = gender
        self.animacy = animacy
        self.nounCases = nounCases
        self.irregularNote = irregularNote
        self.aspect = aspect
        self.aspectPair = aspectPair
        self.transitivity = transitivity
        self.reflexive = reflexive
        self.governance = governance
        self.verbConjugation = verbConjugation
        self.pastForms = pastForms
        self.imperative = imperative
        self.adjectiveForms = adjectiveForms
        self.usageRule = usageRule
    }
}

public struct LexemeCollocation: Codable, Equatable, Sendable, Identifiable {
    public var id: String { phrase }
    public let phrase: String
    public let meaningZh: String
    public let note: String?

    public init(phrase: String, meaningZh: String, note: String? = nil) {
        self.phrase = phrase
        self.meaningZh = meaningZh
        self.note = note
    }
}

public struct LexemeComparison: Codable, Equatable, Sendable, Identifiable {
    public var id: String { targetWord }
    public let targetWord: String
    public let stressed: String
    public let difference: String
    public let exampleRu: String
    public let exampleZh: String

    public init(targetWord: String, stressed: String, difference: String, exampleRu: String, exampleZh: String) {
        self.targetWord = targetWord
        self.stressed = stressed
        self.difference = difference
        self.exampleRu = exampleRu
        self.exampleZh = exampleZh
    }
}

public struct LexemeRelation: Codable, Equatable, Sendable, Identifiable {
    public var id: String { "\(type.rawValue):\(word)" }
    public let word: String
    public let stressed: String
    public let meaningZh: String
    public let type: LexemeRelationType

    public init(word: String, stressed: String, meaningZh: String, type: LexemeRelationType) {
        self.word = word
        self.stressed = stressed
        self.meaningZh = meaningZh
        self.type = type
    }
}

public struct ProLexemeProfile: Identifiable, Equatable, Sendable {
    public let id: String
    public let lemma: String
    public let stressed: String
    public let shortGlossZh: String
    public let posZh: String
    public let senses: [LexemeSense]
    public let grammar: LexemeGrammar?
    public let collocations: [LexemeCollocation]
    public let comparisons: [LexemeComparison]
    public let relations: [LexemeRelation]
    public let memoryTip: String?
    public let searchForms: [WordForm] // ONLY real grammatical inflections (never derived words!)

    public init(
        id: String,
        lemma: String,
        stressed: String,
        shortGlossZh: String,
        posZh: String,
        senses: [LexemeSense],
        grammar: LexemeGrammar? = nil,
        collocations: [LexemeCollocation] = [],
        comparisons: [LexemeComparison] = [],
        relations: [LexemeRelation] = [],
        memoryTip: String? = nil,
        searchForms: [WordForm] = []
    ) {
        self.id = id
        self.lemma = lemma
        self.stressed = stressed
        self.shortGlossZh = shortGlossZh
        self.posZh = posZh
        self.senses = senses
        self.grammar = grammar
        self.collocations = collocations
        self.comparisons = comparisons
        self.relations = relations
        self.memoryTip = memoryTip
        self.searchForms = searchForms
    }

    public var allExamples: [LexemeExample] {
        senses.flatMap(\.examples)
    }

    public var hasGrammarTable: Bool {
        guard let g = grammar else { return false }
        return (g.nounCases?.isEmpty == false)
            || (g.verbConjugation?.isEmpty == false)
            || (g.adjectiveForms?.isEmpty == false)
            || g.usageRule != nil
            || g.aspect != nil
            || g.gender != nil
    }

    /// Generates a deterministic, structured local explanation directly from verified dictionary fields.
    public var structuredExplanationLines: [String] {
        var lines: [String] = []
        lines.append("核心含义：\(stressed)（\(posZh)）— \(shortGlossZh)")
        if let g = grammar {
            lines.append("语法要点：\(g.summaryTag)" + (g.governance.map { "，支配：\($0)" } ?? ""))
        }
        if let firstScene = senses.compactMap(\.scene).first {
            lines.append("使用场景：\(firstScene)")
        }
        if let firstCol = collocations.first {
            lines.append("高频搭配：\(firstCol.phrase)（\(firstCol.meaningZh)）")
        }
        if let firstCmp = comparisons.first {
            lines.append("易混辨析：对比 \(firstCmp.stressed) — \(firstCmp.difference)")
        }
        if let tip = memoryTip, !tip.isEmpty {
            lines.append("记忆建议：\(tip)")
        }
        return lines
    }

    public func toLexeme() -> Lexeme {
        let gloss = posZh.isEmpty ? shortGlossZh : "\(posZh) · \(shortGlossZh)"
        let exs = allExamples.map { "\($0.russian)\n\($0.chinese)" }
        return Lexeme(
            id: id,
            lemma: lemma,
            stress: stressed,
            gloss: gloss,
            forms: searchForms.isEmpty ? nil : searchForms,
            examples: exs.isEmpty ? nil : exs,
            source: nil
        )
    }
}

/// Verified structured dictionary entries for PANGYI-IOS-OPT-003 (24 regression words + homographs).
public enum ProDictionaryCatalog {
    public static func profile(for lexeme: Lexeme) -> ProLexemeProfile? {
        if let byID = byID[lexeme.id] {
            return byID
        }
        let key = RussianTextProcessor.normalizedSearchKey(for: lexeme.lemma)
        let stressKey = (lexeme.stress ?? lexeme.lemma).trimmingCharacters(in: .whitespacesAndNewlines)
        if let exactStress = allProfiles.first(where: { $0.stressed == stressKey }) {
            return exactStress
        }
        return allProfiles.first(where: { RussianTextProcessor.normalizedSearchKey(for: $0.lemma) == key })
    }

    private static let byID: [String: ProLexemeProfile] = Dictionary(
        uniqueKeysWithValues: allProfiles.map { ($0.id, $0) }
    )

    public static let allProfiles: [ProLexemeProfile] = [
        // 1. привет (interjection + noun, приветик strictly classified as derived!)
        ProLexemeProfile(
            id: "pro-privet",
            lemma: "привет",
            stressed: "приве́т",
            shortGlossZh: "你好；嗨；问候，致意",
            posZh: "感叹词 / 名词",
            senses: [
                LexemeSense(
                    id: "privet-1", partOfSpeechZh: "感叹词", glossZh: "你好；嗨",
                    register: "口语 · 非正式", scene: "朋友、同学、同辈见面打招呼",
                    grammarNote: "作感叹词时不发生变格。",
                    examples: [
                        LexemeExample(russian: "Приве́т! Как у тебя́ дела́?", chinese: "你好！你最近怎么样？"),
                        LexemeExample(russian: "Приве́т, давно́ не ви́делись!", chinese: "嗨，好久不见！")
                    ]
                ),
                LexemeSense(
                    id: "privet-2", partOfSpeechZh: "名词", glossZh: "问候；致意；问好",
                    register: "通用", scene: "托人转达问候或书信结尾",
                    grammarNote: "阳性非动物名词；固定搭配 переда́й приве́т（代我问好）。",
                    examples: [
                        LexemeExample(russian: "Переда́й приве́т ма́ме!", chinese: "代我向妈妈问好！"),
                        LexemeExample(russian: "Большо́й приве́т из Москвы́!", chinese: "来自莫斯科的问候！")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "感叹词（不变） / 阳性名词 · 非动物",
                gender: "阳性（作名词时）",
                animacy: "非动物",
                nounCases: [
                    LexemeCaseRow(caseName: "一格 (主格)", singular: "приве́т", plural: "приве́ты"),
                    LexemeCaseRow(caseName: "二格 (属格)", singular: "приве́та", plural: "приве́тов"),
                    LexemeCaseRow(caseName: "三格 (与格)", singular: "приве́ту", plural: "приве́там"),
                    LexemeCaseRow(caseName: "四格 (宾格)", singular: "приве́т", plural: "приве́ты"),
                    LexemeCaseRow(caseName: "五格 (工具格)", singular: "приве́том", plural: "приве́тами"),
                    LexemeCaseRow(caseName: "六格 (前置格)", singular: "о приве́те", plural: "о приве́тах")
                ]
            ),
            collocations: [
                LexemeCollocation(phrase: "переда́ть приве́т кому́", meaningZh: "向某人转达问候", note: "对象用三格"),
                LexemeCollocation(phrase: "большо́й приве́т", meaningZh: "热烈的问候"),
                LexemeCollocation(phrase: "передава́ть приве́т от кого́", meaningZh: "转达来自某人的问候")
            ],
            comparisons: [
                LexemeComparison(
                    targetWord: "здравствуйте", stressed: "здра́вствуйте",
                    difference: "приве́т 仅用于熟人/同辈，здра́вствуйте 用于长辈、老师、陌生人及正式场合。",
                    exampleRu: "Здра́вствуйте, Ан́на Ива́новна! / Приве́т, А́ня!",
                    exampleZh: "安娜·伊万诺夫娜您好！ / 嗨，阿尼娅！"
                )
            ],
            relations: [
                LexemeRelation(word: "приветик", stressed: "приве́тик", meaningZh: "嗨呀（更亲昵/随意的问候）", type: .derived),
                LexemeRelation(word: "приветствие", stressed: "приве́тствие", meaningZh: "问候；致敬", type: .rootFamily),
                LexemeRelation(word: "приветствовать", stressed: "приве́тствовать", meaningZh: "欢迎；致意", type: .rootFamily),
                LexemeRelation(word: "пока", stressed: "пока́", meaningZh: "再见（非正式）", type: .antonym)
            ],
            memoryTip: "重音在第二个音节 приве́т。对朋友说 приве́т，对老师/长辈一定改用 здра́вствуйте。注意 приве́тик 是派生词，不是变格。",
            searchForms: [
                WordForm(surface: "приве́та", label: "单数二格"),
                WordForm(surface: "приве́ты", label: "复数一格")
            ]
        ),

        // 2. здравствуйте
        ProLexemeProfile(
            id: "pro-zdravstvuyte",
            lemma: "здравствуйте",
            stressed: "здра́вствуйте",
            shortGlossZh: "您好；你好（礼貌/正式）",
            posZh: "感叹词",
            senses: [
                LexemeSense(
                    id: "zdr-1", partOfSpeechZh: "感叹词", glossZh: "您好；你好",
                    register: "正式 · 礼貌", scene: "见长辈、老师、客户、陌生人或对多人打招呼",
                    grammarNote: "源自祝愿健康，第一个 в 不发音。",
                    examples: [
                        LexemeExample(russian: "Здра́вствуйте, профе́ссор!", chinese: "教授您好！"),
                        LexemeExample(russian: "Здра́вствуйте, ра́да вас ви́деть.", chinese: "您好，很高兴见到您。")
                    ]
                )
            ],
            grammar: LexemeGrammar(summaryTag: "感叹词 · 无词形变化", usageRule: "对单数熟人可用 здра́вствуй；正式或多人用 здра́вствуйте。"),
            comparisons: [
                LexemeComparison(
                    targetWord: "привет", stressed: "приве́т",
                    difference: "здра́вствуйте 礼貌正式，приве́т 轻松非正式。",
                    exampleRu: "Здра́вствуйте, мо́жно войти́?",
                    exampleZh: "您好，可以进来吗？"
                )
            ],
            relations: [
                LexemeRelation(word: "здравствуй", stressed: "здра́вствуй", meaningZh: "你好（对单数熟人，略正式）", type: .derived),
                LexemeRelation(word: "здоровье", stressed: "здоро́вье", meaningZh: "健康", type: .rootFamily)
            ],
            memoryTip: "字母 в 不发音，读作 [zdrástvujte]。"
        ),

        // 3a. замок (за́мок - castle)
        ProLexemeProfile(
            id: "pro-zamok-castle",
            lemma: "замок",
            stressed: "за́мок",
            shortGlossZh: "城堡；古堡",
            posZh: "名词",
            senses: [
                LexemeSense(
                    id: "zamok-c-1", partOfSpeechZh: "名词", glossZh: "城堡；宫堡",
                    register: "通用", scene: "历史建筑、旅游景点",
                    grammarNote: "重音在第一音节 за́мок，变格时重音固定在词干上。",
                    examples: [
                        LexemeExample(russian: "На горе́ стои́т стари́нный за́мок.", chinese: "山上矗立着一座古老的城堡。"),
                        LexemeExample(russian: "Мы посети́ли за́мок в вы́ходные.", chinese: "我们周末参观了城堡。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "阳性 · 非动物 · 重音在词干",
                gender: "阳性", animacy: "非动物",
                nounCases: [
                    LexemeCaseRow(caseName: "一格", singular: "за́мок", plural: "за́мки"),
                    LexemeCaseRow(caseName: "二格", singular: "за́мка", plural: "за́мков"),
                    LexemeCaseRow(caseName: "三格", singular: "за́мку", plural: "за́мкам"),
                    LexemeCaseRow(caseName: "四格", singular: "за́мок", plural: "за́мки"),
                    LexemeCaseRow(caseName: "五格", singular: "за́мком", plural: "за́мками"),
                    LexemeCaseRow(caseName: "六格", singular: "о за́мке", plural: "о за́мках")
                ]
            ),
            collocations: [
                LexemeCollocation(phrase: "стари́нный за́мок", meaningZh: "古老的城堡"),
                LexemeCollocation(phrase: "средневеко́вый за́мок", meaningZh: "中世纪城堡")
            ],
            comparisons: [
                LexemeComparison(
                    targetWord: "замо́к", stressed: "замо́к",
                    difference: "同形异音词：重音在前 за́мок = 城堡；重音在后 замо́к = 锁。",
                    exampleRu: "В за́мке слома́лся замо́к.",
                    exampleZh: "城堡里的锁坏了。"
                )
            ],
            memoryTip: "高高的城堡重音在前面 за́мок（像塔尖一样先拔高）。",
            searchForms: [WordForm(surface: "за́мка", label: "单数二格"), WordForm(surface: "за́мки", label: "复数一格")]
        ),

        // 3b. замок (замо́к - lock)
        ProLexemeProfile(
            id: "pro-zamok-lock",
            lemma: "замок",
            stressed: "замо́к",
            shortGlossZh: "锁；拉链",
            posZh: "名词",
            senses: [
                LexemeSense(
                    id: "zamok-l-1", partOfSpeechZh: "名词", glossZh: "锁；门锁；挂锁",
                    register: "通用", scene: "家居、安全、日常开关门",
                    grammarNote: "重音在第二音节 замо́к，变格时重音移到词尾。",
                    examples: [
                        LexemeExample(russian: "Дверно́й замо́к закры́т на ключ.", chinese: "门锁用钥匙锁好了。"),
                        LexemeExample(russian: "Ну́жно почини́ть замо́к.", chinese: "需要把锁修一下。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "阳性 · 非动物 · 重音后移",
                gender: "阳性", animacy: "非动物",
                nounCases: [
                    LexemeCaseRow(caseName: "一格", singular: "замо́к", plural: "замки́"),
                    LexemeCaseRow(caseName: "二格", singular: "замка́", plural: "замко́в"),
                    LexemeCaseRow(caseName: "三格", singular: "замку́", plural: "замка́м"),
                    LexemeCaseRow(caseName: "四格", singular: "замо́к", plural: "замки́"),
                    LexemeCaseRow(caseName: "五格", singular: "замко́м", plural: "замка́ми"),
                    LexemeCaseRow(caseName: "六格", singular: "о замке́", plural: "о замка́х")
                ]
            ),
            collocations: [
                LexemeCollocation(phrase: "дверно́й замо́к", meaningZh: "门锁"),
                LexemeCollocation(phrase: "вися́чий замо́к", meaningZh: "挂锁")
            ],
            comparisons: [
                LexemeComparison(
                    targetWord: "за́мок", stressed: "за́мок",
                    difference: "重音在后 замо́к = 锁；重音在前 за́мок = 城堡。",
                    exampleRu: "В за́мке слома́лся замо́к.",
                    exampleZh: "城堡里的锁坏了。"
                )
            ],
            memoryTip: "锁在后面扣上：замо́к（重音落到后面）。",
            searchForms: [WordForm(surface: "замка́", label: "单数二格"), WordForm(surface: "замки́", label: "复数一格")]
        ),

        // 4. учиться
        ProLexemeProfile(
            id: "pro-uchitsya",
            lemma: "учиться",
            stressed: "учи́ться",
            shortGlossZh: "学习；就读",
            posZh: "动词",
            senses: [
                LexemeSense(
                    id: "uch-1", partOfSpeechZh: "动词", glossZh: "学习（技能/行为）；在……就读",
                    register: "通用", scene: "校园、自学技能",
                    grammarNote: "未完成体反身动词；学科/技能用三格（чему́），地点用六格（где）。",
                    examples: [
                        LexemeExample(russian: "Я учу́сь в университе́те.", chinese: "我在大学就读。"),
                        LexemeExample(russian: "Она́ у́чится игра́ть на гита́ре.", chinese: "她在学弹吉他。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "未完成体 · 反身 · 不及物",
                aspect: "未完成体", transitivity: "不及物", reflexive: true,
                governance: "где (六格) / чему́ (三格) / + 不定式",
                verbConjugation: [
                    WordForm(surface: "я учу́сь", label: "现在时 1sg"),
                    WordForm(surface: "ты у́чишься", label: "现在时 2sg"),
                    WordForm(surface: "он/она́ у́чится", label: "现在时 3sg"),
                    WordForm(surface: "мы у́чимся", label: "现在时 1pl"),
                    WordForm(surface: "вы у́читесь", label: "现在时 2pl"),
                    WordForm(surface: "они́ у́чатся", label: "现在时 3pl")
                ],
                pastForms: "учи́лся / учи́лась / учи́лись",
                imperative: "учи́сь / учи́тесь"
            ),
            comparisons: [
                LexemeComparison(
                    targetWord: "изучать", stressed: "изуча́ть",
                    difference: "учи́ться 不接四格宾语（指就读/学技能）；изуча́ть 接四格宾语（指系统钻研学科）。",
                    exampleRu: "Я учу́сь в Москве́ и изуча́ю ру́сский язы́к.",
                    exampleZh: "我在莫斯科上学，学习俄语。"
                )
            ],
            relations: [
                LexemeRelation(word: "учитель", stressed: "учи́тель", meaningZh: "老师", type: .rootFamily),
                LexemeRelation(word: "ученик", stressed: "учени́к", meaningZh: "学生（中小学）", type: .rootFamily)
            ],
            searchForms: [WordForm(surface: "учу́сь", label: "现在时 1sg"), WordForm(surface: "у́чится", label: "现在时 3sg"), WordForm(surface: "учи́лся", label: "过去时阳性")]
        ),

        // 5. изучать
        ProLexemeProfile(
            id: "pro-izuchat",
            lemma: "изучать",
            stressed: "изуча́ть",
            shortGlossZh: "系统学习；研究（学科）",
            posZh: "动词",
            senses: [
                LexemeSense(
                    id: "izu-1", partOfSpeechZh: "动词", glossZh: "学习、钻研（语言、专业、科学）",
                    register: "通用 · 书面", scene: "大学专业、外语学习、科研",
                    grammarNote: "必须接四格直接宾语（что）。",
                    examples: [
                        LexemeExample(russian: "Мы изуча́ем исто́рию и литерату́ру.", chinese: "我们学习历史和文学。"),
                        LexemeExample(russian: "Я изуча́ю ру́сский язы́к два го́да.", chinese: "我学俄语两年了。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "未完成体 · 及物 · 接四格",
                aspect: "未完成体", aspectPair: "изучи́ть", transitivity: "及物", reflexive: false,
                governance: "что (四格)",
                verbConjugation: [
                    WordForm(surface: "я изуча́ю", label: "现在时 1sg"),
                    WordForm(surface: "ты изуча́ешь", label: "现在时 2sg"),
                    WordForm(surface: "он/она́ изуча́ет", label: "现在时 3sg"),
                    WordForm(surface: "мы изуча́ем", label: "现在时 1pl"),
                    WordForm(surface: "они́ изуча́ют", label: "现在时 3pl")
                ],
                pastForms: "изуча́л / изуча́ла / изуча́ли",
                imperative: "изуча́й / изуча́йте"
            ),
            comparisons: [
                LexemeComparison(
                    targetWord: "учиться", stressed: "учи́ться",
                    difference: "изуча́ть 强调系统学习某个对象（接四格）；учи́ться 强调在哪里上学或学做某事。",
                    exampleRu: "Он изуча́ет физи́ку в униве́рситете.",
                    exampleZh: "他在大学学习物理。"
                )
            ],
            searchForms: [WordForm(surface: "изуча́ю", label: "现在时 1sg"), WordForm(surface: "изуча́л", label: "过去时阳性")]
        ),

        // 6. идти
        ProLexemeProfile(
            id: "pro-idti",
            lemma: "идти",
            stressed: "идти́",
            shortGlossZh: "走；去（定向步行）",
            posZh: "动词",
            senses: [
                LexemeSense(
                    id: "idti-1", partOfSpeechZh: "动词", glossZh: "正在走去、前往（单向、当下）",
                    register: "通用", scene: "描述此时此刻正朝某地走去",
                    grammarNote: "定向运动动词，不规则过去时 шёл / шла / шло / шли。",
                    examples: [
                        LexemeExample(russian: "Я сейча́с иду́ в магази́н.", chinese: "我现在正在去商店。"),
                        LexemeExample(russian: "Куда́ ты идёшь?", chinese: "你正要去哪儿？")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "未完成体 · 定向运动动词",
                aspect: "未完成体", aspectPair: "пойти́（开始走）", transitivity: "不及物", reflexive: false,
                governance: "куда́ (в/на + 四格)",
                verbConjugation: [
                    WordForm(surface: "я иду́", label: "现在时 1sg"),
                    WordForm(surface: "ты идёшь", label: "现在时 2sg"),
                    WordForm(surface: "он/она́ идёт", label: "现在时 3sg"),
                    WordForm(surface: "мы идём", label: "现在时 1pl"),
                    WordForm(surface: "они́ иду́т", label: "现在时 3pl")
                ],
                pastForms: "шёл / шла / шло / шли（不规则）",
                imperative: "иди́ / иди́те"
            ),
            comparisons: [
                LexemeComparison(
                    targetWord: "ходить", stressed: "ходи́ть",
                    difference: "идти́ 表示此时单向行进；ходи́ть 表示经常往返或多向行走。",
                    exampleRu: "Я иду́ в шко́лу. / Я ка́ждый день хожу́ в шко́лу.",
                    exampleZh: "我现在正去学校。 / 我每天去学校。"
                )
            ],
            searchForms: [WordForm(surface: "иду́", label: "现在时 1sg"), WordForm(surface: "идёшь", label: "现在时 2sg"), WordForm(surface: "шёл", label: "过去时阳性"), WordForm(surface: "шла", label: "过去时阴性")]
        ),

        // 7. ходить
        ProLexemeProfile(
            id: "pro-khodit",
            lemma: "ходить",
            stressed: "ходи́ть",
            shortGlossZh: "走；常去（不定向/往返步行）",
            posZh: "动词",
            senses: [
                LexemeSense(
                    id: "khod-1", partOfSpeechZh: "动词", glossZh: "经常走、往返、四处走动",
                    register: "通用", scene: "习惯性通勤、去过某地又回来",
                    examples: [
                        LexemeExample(russian: "Я ка́ждый день хожу́ в библиоте́ку.", chinese: "我每天去图书馆。"),
                        LexemeExample(russian: "Вчера́ мы ходи́ли в кино́.", chinese: "昨天我们去看电影了（已回来）。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "未完成体 · 不定向运动动词",
                aspect: "未完成体", transitivity: "不及物", reflexive: false,
                governance: "куда́ (в/на + 四格)",
                verbConjugation: [
                    WordForm(surface: "я хожу́", label: "现在时 1sg"),
                    WordForm(surface: "ты хо́дишь", label: "现在时 2sg"),
                    WordForm(surface: "он/она́ хо́дит", label: "现在时 3sg"),
                    WordForm(surface: "мы хо́дим", label: "现在时 1pl"),
                    WordForm(surface: "они́ хо́дят", label: "现在时 3pl")
                ],
                pastForms: "ходи́л / ходи́ла / ходи́ли",
                imperative: "ходи́ / ходи́те"
            ),
            comparisons: [
                LexemeComparison(
                    targetWord: "идти", stressed: "идти́",
                    difference: "ходи́ть 强调反复/往返/无固定方向；идти́ 强调当下单向行进。",
                    exampleRu: "Вчера́ он ходи́л к врачу́.",
                    exampleZh: "昨天他去看过医生了。"
                )
            ],
            searchForms: [WordForm(surface: "хожу́", label: "现在时 1sg"), WordForm(surface: "ходи́л", label: "过去时阳性")]
        ),

        // 8. ехать
        ProLexemeProfile(
            id: "pro-ekhat",
            lemma: "ехать",
            stressed: "е́хать",
            shortGlossZh: "乘车去；行驶（定向）",
            posZh: "动词",
            senses: [
                LexemeSense(
                    id: "ekh-1", partOfSpeechZh: "动词", glossZh: "正乘交通工具朝某地行驶",
                    register: "通用", scene: "坐地铁/公交/火车/汽车途中",
                    examples: [
                        LexemeExample(russian: "Мы е́дем в аэропо́рт на такси́.", chinese: "我们正打车去机场。"),
                        LexemeExample(russian: "По́езд е́дет в Пеки́н.", chinese: "火车开往北京。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "未完成体 · 定向运动动词（乘车）",
                aspect: "未完成体", aspectPair: "пое́хать", transitivity: "不及物", reflexive: false,
                governance: "куда́ (в/на + 四格) / на чём (六格)",
                verbConjugation: [
                    WordForm(surface: "я е́ду", label: "现在时 1sg"),
                    WordForm(surface: "ты е́дешь", label: "现在时 2sg"),
                    WordForm(surface: "он/она́ е́дет", label: "现在时 3sg"),
                    WordForm(surface: "мы е́дем", label: "现在时 1pl"),
                    WordForm(surface: "они́ е́дут", label: "现在时 3pl")
                ],
                pastForms: "е́хал / е́хала / е́хали",
                imperative: "поезжа́й / поезжа́йте"
            ),
            comparisons: [
                LexemeComparison(
                    targetWord: "ездить", stressed: "е́здить",
                    difference: "е́хать 是此刻单向乘车；е́здить 是经常/往返乘车。",
                    exampleRu: "Я ча́сто е́зжу в Шанха́й на по́езде.",
                    exampleZh: "我常坐火车去上海。"
                )
            ],
            searchForms: [WordForm(surface: "е́ду", label: "现在时 1sg"), WordForm(surface: "е́хал", label: "过去时阳性")]
        ),

        // 9. ездить
        ProLexemeProfile(
            id: "pro-ezdit",
            lemma: "ездить",
            stressed: "е́здить",
            shortGlossZh: "常乘车去；往返行驶（不定向）",
            posZh: "动词",
            senses: [
                LexemeSense(
                    id: "ezd-1", partOfSpeechZh: "动词", glossZh: "经常乘车前往某地或去过已回",
                    register: "通用", scene: "旅行经历、日常乘车通勤",
                    examples: [
                        LexemeExample(russian: "Ле́том мы е́здили в Со́чи.", chinese: "夏天我们去了索契（已返回）。"),
                        LexemeExample(russian: "Я е́зжу на рабо́ту на метро́.", chinese: "我坐地铁上班。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "未完成体 · 不定向运动动词（乘车）",
                aspect: "未完成体", transitivity: "不及物", reflexive: false,
                governance: "куда́ (в/на + 四格) / на чём (六格)",
                verbConjugation: [
                    WordForm(surface: "я е́зжу", label: "现在时 1sg"),
                    WordForm(surface: "ты е́здишь", label: "现在时 2sg"),
                    WordForm(surface: "он/она́ е́здит", label: "现在时 3sg"),
                    WordForm(surface: "они́ е́здят", label: "现在时 3pl")
                ],
                pastForms: "е́здил / е́здила / е́здили"
            ),
            searchForms: [WordForm(surface: "е́зжу", label: "现在时 1sg"), WordForm(surface: "е́здил", label: "过去时阳性")]
        ),

        // 10. говорить
        ProLexemeProfile(
            id: "pro-govorit",
            lemma: "говорить",
            stressed: "говори́ть",
            shortGlossZh: "说；讲；交谈",
            posZh: "动词",
            senses: [
                LexemeSense(
                    id: "gov-1", partOfSpeechZh: "动词", glossZh: "说某语言、持续交谈",
                    register: "通用", scene: "日常对话、介绍语言能力",
                    examples: [
                        LexemeExample(russian: "Я немного говорю́ по-ру́сски.", chinese: "我会说一点俄语。"),
                        LexemeExample(russian: "О чём вы говори́те?", chinese: "你们在聊什么？")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "未完成体 · 对应完成体 сказа́ть",
                aspect: "未完成体", aspectPair: "сказа́ть", transitivity: "及物/不及物", reflexive: false,
                governance: "кому́ (三格) / о чём (六格) / что (四格)",
                verbConjugation: [
                    WordForm(surface: "я говорю́", label: "现在时 1sg"),
                    WordForm(surface: "ты говори́шь", label: "现在时 2sg"),
                    WordForm(surface: "он/она́ говори́т", label: "现在时 3sg"),
                    WordForm(surface: "мы говори́м", label: "现在时 1pl"),
                    WordForm(surface: "они́ говоря́т", label: "现在时 3pl")
                ],
                pastForms: "говори́л / говори́ла / говори́ли",
                imperative: "говори́ / говори́те"
            ),
            comparisons: [
                LexemeComparison(
                    targetWord: "сказать", stressed: "сказа́ть",
                    difference: "говори́ть 强调说话过程/习惯/语言能力（未完成体）；сказа́ть 强调一次性说完某个信息（完成体）。",
                    exampleRu: "Он до́лго говори́л, но ничего́ не сказа́л.",
                    exampleZh: "他说了很久，但什么也没说明白。"
                )
            ],
            searchForms: [WordForm(surface: "говорю́", label: "现在时 1sg"), WordForm(surface: "говори́л", label: "过去时阳性")]
        ),

        // 11. сказать
        ProLexemeProfile(
            id: "pro-skazat",
            lemma: "сказать",
            stressed: "сказа́ть",
            shortGlossZh: "说（一次）；告诉",
            posZh: "动词",
            senses: [
                LexemeSense(
                    id: "skz-1", partOfSpeechZh: "动词", glossZh: "把某个具体的话说出来、告诉",
                    register: "通用", scene: "问路、转达信息",
                    examples: [
                        LexemeExample(russian: "Скажи́те, пожа́луйста, где метро́?", chinese: "请问地铁站在哪儿？"),
                        LexemeExample(russian: "Он сказа́л, что придёт за́втра.", chinese: "他说他明天会来。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "完成体 · 对应未完成体 говори́ть",
                aspect: "完成体", aspectPair: "говори́ть", transitivity: "及物", reflexive: false,
                governance: "что (四格) / кому́ (三格)",
                verbConjugation: [
                    WordForm(surface: "я скажу́", label: "将来时 1sg"),
                    WordForm(surface: "ты ска́жешь", label: "将来时 2sg"),
                    WordForm(surface: "он/она́ ска́жет", label: "将来时 3sg"),
                    WordForm(surface: "мы ска́жем", label: "将来时 1pl"),
                    WordForm(surface: "они́ ска́жут", label: "将来时 3pl")
                ],
                pastForms: "сказа́л / сказа́ла / сказа́ли",
                imperative: "скажи́ / скажи́те"
            ),
            searchForms: [WordForm(surface: "скажу́", label: "将来时 1sg"), WordForm(surface: "сказа́л", label: "过去时阳性")]
        ),

        // 12. человек (+ люди irregular plural)
        ProLexemeProfile(
            id: "pro-chelovek",
            lemma: "человек",
            stressed: "челове́к",
            shortGlossZh: "人；个人（不规则复数 лю́ди）",
            posZh: "名词",
            senses: [
                LexemeSense(
                    id: "chl-1", partOfSpeechZh: "名词", glossZh: "人；人类个体",
                    register: "通用", scene: "描述人物数量与品质",
                    grammarNote: "复数为异干词 лю́ди（不规则！）。但接 5 以上数量词时常用 челове́к（пять челове́к）。",
                    examples: [
                        LexemeExample(russian: "Это о́чень до́брый челове́к.", chinese: "这是一个非常善良的人。"),
                        LexemeExample(russian: "На пло́щади мно́го люде́й.", chinese: "广场上有很多人。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "阳性 · 动物 · 异干复数 лю́ди",
                gender: "阳性", animacy: "动物",
                nounCases: [
                    LexemeCaseRow(caseName: "一格", singular: "челове́к", plural: "лю́ди"),
                    LexemeCaseRow(caseName: "二格", singular: "челове́ка", plural: "люде́й"),
                    LexemeCaseRow(caseName: "三格", singular: "челове́ку", plural: "лю́дям"),
                    LexemeCaseRow(caseName: "四格", singular: "челове́ка", plural: "люде́й"),
                    LexemeCaseRow(caseName: "五格", singular: "челове́ком", plural: "людьми́"),
                    LexemeCaseRow(caseName: "六格", singular: "о челове́ке", plural: "о лю́дях")
                ],
                irregularNote: "复数一格为 лю́ди，二格 люде́й，五格 люди́→людьми́；但数词 5+ 后用 челове́к（например: пять челове́к）。"
            ),
            searchForms: [WordForm(surface: "лю́ди", label: "复数一格"), WordForm(surface: "люде́й", label: "复数二格"), WordForm(surface: "челове́ка", label: "单数二格")]
        ),

        // 13. друг (+ друзья irregular plural)
        ProLexemeProfile(
            id: "pro-drug",
            lemma: "друг",
            stressed: "друг",
            shortGlossZh: "朋友（不规则复数 друзья́）",
            posZh: "名词",
            senses: [
                LexemeSense(
                    id: "drg-1", partOfSpeechZh: "名词", glossZh: "朋友；友人",
                    register: "通用", scene: "社交、介绍同伴",
                    examples: [
                        LexemeExample(russian: "Это мой лу́чший друг.", chinese: "这是我最好的朋友。"),
                        LexemeExample(russian: "Мои́ друзья́ живу́т в Санкт-Петербу́рге.", chinese: "我的朋友们住在圣彼得堡。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "阳性 · 动物 · 不规则复数 друзья́",
                gender: "阳性", animacy: "动物",
                nounCases: [
                    LexemeCaseRow(caseName: "一格", singular: "друг", plural: "друзья́"),
                    LexemeCaseRow(caseName: "二格", singular: "дру́га", plural: "друзе́й"),
                    LexemeCaseRow(caseName: "三格", singular: "дру́гу", plural: "друзья́м"),
                    LexemeCaseRow(caseName: "四格", singular: "дру́га", plural: "друзе́й"),
                    LexemeCaseRow(caseName: "五格", singular: "дру́гом", plural: "друзья́ми"),
                    LexemeCaseRow(caseName: "六格", singular: "о дру́ге", plural: "о друзья́х")
                ],
                irregularNote: "复数发生 г → зь 交替：друзья́ / друзе́й。"
            ),
            relations: [
                LexemeRelation(word: "подруга", stressed: "подру́га", meaningZh: "女性朋友", type: .rootFamily),
                LexemeRelation(word: "дружба", stressed: "дру́жба", meaningZh: "友谊", type: .rootFamily)
            ],
            searchForms: [WordForm(surface: "дру́га", label: "单数二格"), WordForm(surface: "друзья́", label: "复数一格"), WordForm(surface: "друзе́й", label: "复数二格")]
        ),

        // 14. книга
        ProLexemeProfile(
            id: "pro-kniga",
            lemma: "книга",
            stressed: "кни́га",
            shortGlossZh: "书；书籍",
            posZh: "名词",
            senses: [
                LexemeSense(
                    id: "kn-1", partOfSpeechZh: "名词", glossZh: "书；读物",
                    register: "通用", scene: "阅读、图书馆、书店",
                    examples: [
                        LexemeExample(russian: "Это о́чень интере́сная кни́га.", chinese: "这是一本非常有趣的书。"),
                        LexemeExample(russian: "Я купи́л две но́вые кни́ги.", chinese: "我买了两本新书。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "阴性 · 非动物",
                gender: "阴性", animacy: "非动物",
                nounCases: [
                    LexemeCaseRow(caseName: "一格", singular: "кни́га", plural: "кни́ги"),
                    LexemeCaseRow(caseName: "二格", singular: "кни́ги", plural: "книг"),
                    LexemeCaseRow(caseName: "三格", singular: "кни́ге", plural: "кни́гам"),
                    LexemeCaseRow(caseName: "四格", singular: "кни́гу", plural: "кни́ги"),
                    LexemeCaseRow(caseName: "五格", singular: "кни́гой", plural: "кни́гами"),
                    LexemeCaseRow(caseName: "六格", singular: "о кни́ге", plural: "о кни́гах")
                ]
            ),
            searchForms: [WordForm(surface: "кни́ги", label: "单数二格/复数一格"), WordForm(surface: "кни́гу", label: "单数四格"), WordForm(surface: "кни́ге", label: "单数三格/六格")]
        ),

        // 15. хороший
        ProLexemeProfile(
            id: "pro-khoroshiy",
            lemma: "хороший",
            stressed: "хоро́ший",
            shortGlossZh: "好的；优秀的；愉快的",
            posZh: "形容词",
            senses: [
                LexemeSense(
                    id: "khor-1", partOfSpeechZh: "形容词", glossZh: "质量好、品行好、天气/心情好",
                    register: "通用",
                    examples: [
                        LexemeExample(russian: "Сего́дня о́чень хоро́шая пого́да.", chinese: "今天天气很好。"),
                        LexemeExample(russian: "Он хоро́ший друг.", chinese: "他是个好朋友。")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "性质形容词 · 不规则比较级 лу́чше",
                adjectiveForms: [
                    WordForm(surface: "хоро́ший / хоро́шая / хоро́шее / хоро́шие", label: "长尾（阳/阴/中/复）"),
                    WordForm(surface: "хоро́ш / хороша́ / хорошо́ / хороши́", label: "短尾（阳/阴/中/复）"),
                    WordForm(surface: "лу́чше", label: "比较级（更好）")
                ]
            ),
            relations: [
                LexemeRelation(word: "плохой", stressed: "плохо́й", meaningZh: "坏的；差的", type: .antonym),
                LexemeRelation(word: "хорошо", stressed: "хорошо́", meaningZh: "好地；好的（副词）", type: .derived)
            ],
            searchForms: [WordForm(surface: "хоро́шая", label: "阴性"), WordForm(surface: "хоро́шее", label: "中性"), WordForm(surface: "хоро́шие", label: "复数")]
        ),

        // 16. красивый
        ProLexemeProfile(
            id: "pro-krasivyy",
            lemma: "красивый",
            stressed: "краси́вый",
            shortGlossZh: "美丽的；漂亮的",
            posZh: "形容词",
            senses: [
                LexemeSense(
                    id: "krs-1", partOfSpeechZh: "形容词", glossZh: "外观漂亮、动听、优美",
                    register: "通用",
                    examples: [
                        LexemeExample(russian: "Э́тот го́род о́чень краси́вый.", chinese: "这座城市非常美丽。"),
                        LexemeExample(russian: "Кака́я краси́вая пе́сня!", chinese: "多动听的歌啊！")
                    ]
                )
            ],
            grammar: LexemeGrammar(
                summaryTag: "性质形容词",
                adjectiveForms: [
                    WordForm(surface: "краси́вый / краси́вая / краси́вое / краси́вые", label: "长尾（阳/阴/中/复）"),
                    WordForm(surface: "краси́в / краси́ва / краси́во / краси́вы", label: "短尾（阳/阴/中/复）"),
                    WordForm(surface: "краси́вее", label: "比较级")
                ]
            ),
            searchForms: [WordForm(surface: "краси́вая", label: "阴性"), WordForm(surface: "краси́вые", label: "复数")]
        ),

        // 17. можно
        ProLexemeProfile(
            id: "pro-mozhno",
            lemma: "можно",
            stressed: "мо́жно",
            shortGlossZh: "可以；允许",
            posZh: "谓语副词",
            senses: [
                LexemeSense(
                    id: "mzh-1", partOfSpeechZh: "谓语副词", glossZh: "请求许可或表示客观上可能",
                    register: "通用",
                    grammarNote: "通常与动词不定式连用（мо́жно + инф.）；人称主体用三格（мне мо́жно）。",
                    examples: [
                        LexemeExample(russian: "Мо́жно войти́?", chinese: "可以进来吗？"),
                        LexemeExample(russian: "Здесь мо́жно фотографи́ровать?", chinese: "这里可以拍照吗？")
                    ]
                )
            ],
            grammar: LexemeGrammar(summaryTag: "谓语副词 · 无词形变化", usageRule: "кому́ (三格) + мо́жно + 不定式；反义常用 нельзя́（禁止/不行）。"),
            relations: [
                LexemeRelation(word: "нельзя", stressed: "нельзя́", meaningZh: "不可以；禁止", type: .antonym)
            ]
        ),

        // 18. нужно
        ProLexemeProfile(
            id: "pro-nuzhno",
            lemma: "нужно",
            stressed: "ну́жно",
            shortGlossZh: "需要；必须；应该",
            posZh: "谓语副词",
            senses: [
                LexemeSense(
                    id: "nzh-1", partOfSpeechZh: "谓语副词", glossZh: "表示有必要做某事",
                    register: "通用",
                    grammarNote: "主体用三格（мне ну́жно + 不定式）。",
                    examples: [
                        LexemeExample(russian: "Мне ну́жно вы́учить но́вые слова́.", chinese: "我需要背新单词。"),
                        LexemeExample(russian: "Нам ну́жно торопи́ться.", chinese: "我们得快点了。")
                    ]
                )
            ],
            grammar: LexemeGrammar(summaryTag: "谓语副词 · 无词形变化", usageRule: "кому́ (三格) + ну́жно + 不定式；修饰名词时改用 ну́жен / нужна́ / ну́жно / нужны́。"),
            relations: [
                LexemeRelation(word: "надо", stressed: "на́до", meaningZh: "需要；得（更口语）", type: .synonym)
            ]
        ),

        // 19. в
        ProLexemeProfile(
            id: "pro-v",
            lemma: "в",
            stressed: "в",
            shortGlossZh: "在……里面；去/往……（前置词）",
            posZh: "前置词",
            senses: [
                LexemeSense(
                    id: "v-1", partOfSpeechZh: "前置词", glossZh: "去往内部（方向，接四格）",
                    examples: [LexemeExample(russian: "Я иду́ в шко́лу.", chinese: "我去学校。")]
                ),
                LexemeSense(
                    id: "v-2", partOfSpeechZh: "前置词", glossZh: "在……内部（位置，接六格）",
                    examples: [LexemeExample(russian: "Я учу́сь в университе́те.", chinese: "我在大学学习。")]
                )
            ],
            grammar: LexemeGrammar(summaryTag: "前置词 · 支配四格（方向）/ 六格（地点）", usageRule: "问 куда́?（去哪）用 в + 四格；问 где?（在哪）用 в + 六格。反义来源前置词为 из（+ 二格）。"),
            relations: [LexemeRelation(word: "из", stressed: "из", meaningZh: "从……里面出来（+ 二格）", type: .antonym)]
        ),

        // 20. на
        ProLexemeProfile(
            id: "pro-na",
            lemma: "на",
            stressed: "на",
            shortGlossZh: "在……上面；去/往……（前置词）",
            posZh: "前置词",
            senses: [
                LexemeSense(
                    id: "na-1", partOfSpeechZh: "前置词", glossZh: "表面、活动或交通工具（方向四格 / 位置六格）",
                    examples: [
                        LexemeExample(russian: "Кни́га лежи́т на столе́.", chinese: "书放在桌子上。"),
                        LexemeExample(russian: "Я е́ду на рабо́ту на метро́.", chinese: "我坐地铁去上班。")
                    ]
                )
            ],
            grammar: LexemeGrammar(summaryTag: "前置词 · 支配四格（方向）/ 六格（地点、交通工具）", usageRule: "问 куда́? 用 на + 四格；问 где? 用 на + 六格；反义来源前置词为 с（+ 二格）。"),
            relations: [LexemeRelation(word: "с", stressed: "с", meaningZh: "从……上面下来（+ 二格）", type: .antonym)]
        ),

        // 21. из
        ProLexemeProfile(
            id: "pro-iz",
            lemma: "из",
            stressed: "из",
            shortGlossZh: "从……里面；来自（前置词）",
            posZh: "前置词",
            senses: [
                LexemeSense(
                    id: "iz-1", partOfSpeechZh: "前置词", glossZh: "表示来源、国籍或从内部离开",
                    examples: [
                        LexemeExample(russian: "Я из Кита́я.", chinese: "我来自中国。"),
                        LexemeExample(russian: "Он вы́шел из до́ма.", chinese: "他从家里出来了。")
                    ]
                )
            ],
            grammar: LexemeGrammar(summaryTag: "前置词 · 支配二格", usageRule: "与 в 对应：в Кита́й → в Кита́е → из Кита́я。")
        ),

        // 22. с
        ProLexemeProfile(
            id: "pro-s",
            lemma: "с",
            stressed: "с",
            shortGlossZh: "与/和（五格）；从……来（二格）",
            posZh: "前置词",
            senses: [
                LexemeSense(
                    id: "s-1", partOfSpeechZh: "前置词", glossZh: "和……一起（支配五格）",
                    examples: [LexemeExample(russian: "Я пью чай с лимо́ном.", chinese: "我喝柠檬茶。")]
                ),
                LexemeSense(
                    id: "s-2", partOfSpeechZh: "前置词", glossZh: "从……表面/活动返回（支配二格）",
                    examples: [LexemeExample(russian: "Он верну́лся с рабо́ты.", chinese: "他下班回来了。")]
                )
            ],
            grammar: LexemeGrammar(summaryTag: "前置词 · 支配五格（伴随）/ 二格（来源）", usageRule: "表示伴随/配料用 с + 五格；与 на 对应表示离开时用 с + 二格。")
        )
    ]
}
