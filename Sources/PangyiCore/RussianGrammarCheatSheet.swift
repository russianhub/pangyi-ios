import Foundation

public enum GrammarCheatCategory: String, CaseIterable, Identifiable, Sendable, Hashable {
    case nounCases
    case adjectives
    case prepositions
    case verbConjugation
    case motionVerbs
    case participles

    public var id: String { rawValue }

    public var titleZh: String {
        switch self {
        case .nounCases: return "名词六格"
        case .adjectives: return "形容词·代词"
        case .prepositions: return "前置词支配格"
        case .verbConjugation: return "动词变位·体"
        case .motionVerbs: return "运动动词"
        case .participles: return "形动词·句型"
        }
    }

    public var titleRu: String {
        switch self {
        case .nounCases: return "Падежи сущ."
        case .adjectives: return "Прил. и мест."
        case .prepositions: return "Предлоги"
        case .verbConjugation: return "Глаголы и вид"
        case .motionVerbs: return "Гл. движения"
        case .participles: return "Причастия"
        }
    }

    public var iconName: String {
        switch self {
        case .nounCases: return "tablecells.fill"
        case .adjectives: return "textformat.abc"
        case .prepositions: return "arrow.triangle.branch"
        case .verbConjugation: return "bolt.circle.fill"
        case .motionVerbs: return "figure.walk"
        case .participles: return "text.quote"
        }
    }
}

public struct GrammarCheatRow: Identifiable, Sendable, Hashable {
    public let id: String
    public let label: String
    public let value: String

    public init(id: String, label: String, value: String) {
        self.id = id
        self.label = label
        self.value = value
    }
}

public struct GrammarCheatCard: Identifiable, Sendable, Hashable {
    public let id: String
    public let category: GrammarCheatCategory
    public let badge: String
    public let titleZh: String
    public let titleRu: String
    public let summaryZh: String
    public let summaryRu: String
    public let rows: [GrammarCheatRow]
    public let exampleRuStressed: String
    public let exampleZh: String
    public let examTipZh: String
    public let keywords: [String]

    public init(
        id: String,
        category: GrammarCheatCategory,
        badge: String,
        titleZh: String,
        titleRu: String,
        summaryZh: String,
        summaryRu: String,
        rows: [GrammarCheatRow],
        exampleRuStressed: String,
        exampleZh: String,
        examTipZh: String,
        keywords: [String]
    ) {
        self.id = id
        self.category = category
        self.badge = badge
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.summaryZh = summaryZh
        self.summaryRu = summaryRu
        self.rows = rows
        self.exampleRuStressed = exampleRuStressed
        self.exampleZh = exampleZh
        self.examTipZh = examTipZh
        self.keywords = keywords
    }
}

public enum RussianGrammarCheatSheet {
    public static let cards: [GrammarCheatCard] = [
        // MARK: - 1. 名词六格
        GrammarCheatCard(
            id: "noun-genitive",
            category: .nounCases,
            badge: "二格 · Р.п.",
            titleZh: "名词第二格（属格 · кого́ / чего́）",
            titleRu: "Родительный падеж существительных",
            summaryZh: "表所属、否定不存在（нет + 二格）、数量（2-4 单数二格，5+ 复数二格）及时间/来源前置词。",
            summaryRu: "Принадлежность, отсутствие (нет), количество и предлоги из/от/до/у/без/для.",
            rows: [
                GrammarCheatRow(id: "g-m", label: "阳性 / 中性单数", value: "-а / -я（студе́нт→студе́нта，мо́ре→мо́ря）"),
                GrammarCheatRow(id: "g-f", label: "阴性单数", value: "-ы / -и（кни́га→кни́ги，тетра́дь→тетра́ди）"),
                GrammarCheatRow(id: "g-p", label: "复数二格", value: "-ов/-ев/-ей / 零词尾（студе́нтов，книг，море́й）"),
            ],
            exampleRuStressed: "У меня́ сего́дня нет свобо́дного вре́мени.",
            exampleZh: "我今天没有空闲时间。",
            examTipZh: "高频陷阱：г/к/х/ж/ч/ш/щ 后不写 ы 写 и；阴性 -а 和中性 -о 复数二格常为零词尾（книг, окон）。",
            keywords: ["二格", "属格", "нет", "кого", "чего", "复数二格", "родительный", "genitive"]
        ),
        GrammarCheatCard(
            id: "noun-dative",
            category: .nounCases,
            badge: "三格 · Д.п.",
            titleZh: "名词第三格（与格 · кому́ / чему́）",
            titleRu: "Дательный падеж существительных",
            summaryZh: "表动作对象（给/帮/告诉某人）、年龄（Мне 18 лет）、需要/可以（на́до/мо́жно）及前置词 к / по。",
            summaryRu: "Адресат действия, возраст, безличные конструкции (нужно/можно) и предлоги к/по.",
            rows: [
                GrammarCheatRow(id: "d-m", label: "阳性 / 中性单数", value: "-у / -ю（друг→дру́гу，окно́→окну́）"),
                GrammarCheatRow(id: "d-f", label: "阴性单数", value: "-е / -и（сестра́→сестре́，Росси́я→Росси́и）"),
                GrammarCheatRow(id: "d-p", label: "复数三格", value: "-ам / -ям（друзья́м，кни́гам，моря́м）"),
            ],
            exampleRuStressed: "Я по́мог млáдшему бра́ту реши́ть зада́чу.",
            exampleZh: "我帮弟弟解出了这道题。",
            examTipZh: "以 -ия 结尾的阴性名词（исто́рия, аудито́рия）三格和六格词尾都是 -ии，不是 -ие。",
            keywords: ["三格", "与格", "кому", "чему", "к", "по", "年龄", "дательный", "dative"]
        ),
        GrammarCheatCard(
            id: "noun-accusative",
            category: .nounCases,
            badge: "四格 · В.п.",
            titleZh: "名词第四格（宾格 · кого́ / что）",
            titleRu: "Винительный падеж существительных",
            summaryZh: "及物动词直接宾语、方向（в/на + 四格表“去哪里”）、星期几（в понеде́льник）与持续时长。",
            summaryRu: "Прямое дополнение, направление (куда?), дни недели и длительность.",
            rows: [
                GrammarCheatRow(id: "a-m-in", label: "阳性无动物 / 中性", value: "同第一格（чита́ть журна́л，видеть окно́）"),
                GrammarCheatRow(id: "a-m-an", label: "阳性动物名词", value: "同第二格 -а/-я（знать студе́нта，видеть врача́）"),
                GrammarCheatRow(id: "a-f", label: "阴性单数", value: "-а→-у，-я→-ю，-ь 不变（кни́гу，пе́сню，тетра́дь）"),
                GrammarCheatRow(id: "a-p", label: "复数四格", value: "无动物同复一；动物名词同复二"),
            ],
            exampleRuStressed: "В суббо́ту мы идём в музе́й на вы́ставку.",
            exampleZh: "星期六我们去博物馆看展览。",
            examTipZh: "高考必考区分：阳性动物名词四格变化（люблю́ бра́та），无动物不变（люблю́ го́род）。",
            keywords: ["四格", "宾格", "кого", "что", "动物名词", "方向", "винительный", "accusative"]
        ),
        GrammarCheatCard(
            id: "noun-instrumental",
            category: .nounCases,
            badge: "五格 · Т.п.",
            titleZh: "名词第五格（工具格 · кем / чем）",
            titleRu: "Творительный падеж существительных",
            summaryZh: "表工具方式、职业身份（быть/стать/рабо́тать + 五格）、共同伴随（с + 五格）与兴趣（интересова́ться）。",
            summaryRu: "Орудие действия, профессия (стать/работать), совместность (с) и глаголы заниматься/интересоваться.",
            rows: [
                GrammarCheatRow(id: "i-m", label: "阳性 / 中性单数", value: "-ом / -ем（врач→врачо́м，учи́тель→учи́телем）"),
                GrammarCheatRow(id: "i-f", label: "阴性单数", value: "-ой / -ей / -ью（сестро́й，землёй，тетра́дью）"),
                GrammarCheatRow(id: "i-p", label: "复数五格", value: "-ами / -ями（друзья́ми，кни́гами）"),
            ],
            exampleRuStressed: "Он мечта́ет стать инжене́ром и занима́ться нау́кой.",
            exampleZh: "他梦想成为工程师并从事科学研究。",
            examTipZh: "记住高频支配五格动词：занима́ться（从事）、интересова́ться（对…感兴趣）、горди́ться（以…自豪）、пользова́ться（使用）。",
            keywords: ["五格", "工具格", "кем", "чем", "职业", "заниматься", "творительный", "instrumental"]
        ),
        GrammarCheatCard(
            id: "noun-prepositional",
            category: .nounCases,
            badge: "六格 · П.п.",
            titleZh: "名词第六格（前置格 · о ком / о чём / где）",
            titleRu: "Предложный падеж существительных",
            summaryZh: "必须与前置词连用：表静止位置（в/на + 六格）、谈论对象（о/об + 六格）、月份与交通工具（на по́езде）。",
            summaryRu: "Местонахождение (в/на), объект речи (о/об), месяцы и транспорт.",
            rows: [
                GrammarCheatRow(id: "p-std", label: "阳/阴/中常规单数", value: "-е（в го́роде，на столе́，в Москве́）"),
                GrammarCheatRow(id: "p-ii", label: "-ий/-ие/-ия 结尾", value: "-ии（в санато́рии，в зда́нии，в Росси́и）"),
                GrammarCheatRow(id: "p-u", label: "特殊重音 -у́（处所）", value: "в лесу́，в саду́，на берегу́，в аэропорту́，в году́"),
                GrammarCheatRow(id: "p-pl", label: "复数六格", value: "-ах / -ях（в города́х，о друзья́х）"),
            ],
            exampleRuStressed: "В э́том зда́нии мы говори́ли о ру́сской литерату́ре.",
            exampleZh: "在这栋楼里我们谈论了俄罗斯文学。",
            examTipZh: "在表示“在…里/上”时注意特殊重音 -у́：в шкафу́、на полу́、на мосту́、в углу́。",
            keywords: ["六格", "前置格", "где", "о ком", "о чём", "в лесу", "предложный", "prepositional"]
        ),

        // MARK: - 2. 形容词 & 代词
        GrammarCheatCard(
            id: "adj-declension",
            category: .adjectives,
            badge: "形容词变格",
            titleZh: "形容词单复数六格词尾总表",
            titleRu: "Склонение прилагательных",
            summaryZh: "形容词永远与所修饰名词保持“性、数、格”一致；阳性与中性在二、三、五、六格词尾完全相同。",
            summaryRu: "Согласование в роде, числе и падеже; совпадение окончаний м.р. и ср.р. в Р., Д., Т., П. падежах.",
            rows: [
                GrammarCheatRow(id: "adj-m", label: "阳/中性（二/三/五/六）", value: "-ого(-его) / -ому(-ему) / -ым(-им) / -ом(-ем)"),
                GrammarCheatRow(id: "adj-f", label: "阴性（二/三/五/六同形）", value: "全为 -ой / -ей；四格为 -ую / -юю"),
                GrammarCheatRow(id: "adj-p", label: "复数（二/三/五/六）", value: "-ых(-их) / -ым(-им) / -ыми(-ими) / -ых(-их)"),
            ],
            exampleRuStressed: "Мы гуля́ли по ти́хой у́лице с хоро́шими друзья́ми.",
            exampleZh: "我们和好朋友们沿着安静的街道散步。",
            examTipZh: "超实用口诀：阴性形容词除了一格（-ая/-яя）和四格（-ую/-юю），其余二三五六格清一色都是 -ой / -ей！",
            keywords: ["形容词", "变格", "ого", "ому", "ой", "ую", "прилагательные", "adjective"]
        ),
        GrammarCheatCard(
            id: "pronoun-personal",
            category: .adjectives,
            badge: "人称代词",
            titleZh: "人称代词（я / ты / он / она́ / мы / вы / они́）六格",
            titleRu: "Склонение личных местоимений",
            summaryZh: "第三人称代词（он/она́/они́）前面有前置词时，必须加字母 н-（у него́, к ней, с ни́ми）。",
            summaryRu: "После предлогов к формам он/она/они добавляется н-: у него, к ней, о них.",
            rows: [
                GrammarCheatRow(id: "pr-1", label: "я / ты（二四 · 三 · 五 · 六）", value: "меня́/тебя́ · мне/тебе́ · мной/тобо́й · обо мне́/о тебе́"),
                GrammarCheatRow(id: "pr-3", label: "он/оно́ · она́（加前置词）", value: "него́/нему́/ним/нём · неё/ней/ней/ней"),
                GrammarCheatRow(id: "pr-pl", label: "мы / вы / они́（二四 · 三 · 五）", value: "нас/вас/их · нам/вам/им · на́ми/ва́ми/и́ми"),
            ],
            exampleRuStressed: "Я часто перепи́сываюсь с ней и скуча́ю по ним.",
            exampleZh: "我经常和她通信，也很想念他们。",
            examTipZh: "易错点：物主代词 его́/её/их 前加前置词绝对不加 н-（у его́ дру́га，不是 у него́ дру́га）。",
            keywords: ["代词", "人称代词", "него", "ней", "них", "меня", "местоимения", "pronoun"]
        ),

        // MARK: - 3. 前置词支配格
        GrammarCheatCard(
            id: "prep-direction-location",
            category: .prepositions,
            badge: "方向 vs 位置",
            titleZh: "в / на / под / за：四格（去向）vs 六格/五格（静止）",
            titleRu: "Предлоги направления и места (куда? vs где?)",
            summaryZh: "俄语空间前置词核心逻辑：动态“去哪里”配四格，静态“在哪里”配六格（в/на）或五格（под/за）。",
            summaryRu: "Движение (куда?) требует В.п., статика (где?) — П.п. (в/на) или Т.п. (под/за).",
            rows: [
                GrammarCheatRow(id: "pl-vn", label: "в / на", value: "去哪儿→四格（в шко́лу）；在哪儿→六格（в шко́ле）"),
                GrammarCheatRow(id: "pl-pz", label: "под / за", value: "放到下面/后面→四格；在下面/后面→五格（под столо́м）"),
                GrammarCheatRow(id: "pl-out", label: "对应离开（отку́да）", value: "в ↔ из + 二格；на ↔ с + 二格；к ↔ от + 二格"),
            ],
            exampleRuStressed: "Он положи́л кни́гу на стол, а тепе́рь она́ лежи́т на столе́.",
            exampleZh: "他把书放到了桌子上，现在书正躺在桌子上。",
            examTipZh: "配对铁律：в ↔ из（в библиоте́ку / из библиоте́ки），на ↔ с（на вокза́л / с вокза́ла），к ↔ от（к врачу́ / от врача́）。",
            keywords: ["前置词", "в", "на", "из", "с", "под", "за", "куда", "где", "откуда", "preposition"]
        ),
        GrammarCheatCard(
            id: "prep-genitive-pack",
            category: .prepositions,
            badge: "支配二格",
            titleZh: "高频二格前置词全家桶",
            titleRu: "Предлоги с родительным падежом",
            summaryZh: "二格是俄语前置词数量最多的格，记住高频组即可秒杀完形与单选。",
            summaryRu: "Самая многочисленная группа предлогов в русском языке.",
            rows: [
                GrammarCheatRow(id: "pg-1", label: "空间来源与附近", value: "из（从里）, с（从表面）, от（离开某人）, у（在…旁）, о́коло（附近）, вокру́г（周围）"),
                GrammarCheatRow(id: "pg-2", label: "时间先后", value: "до（…之前/直到）, по́сле（…之后）, во вре́мя（在…期间）"),
                GrammarCheatRow(id: "pg-3", label: "逻辑关系", value: "без（没有）, для（为了）, кро́ме（除了）, из-за（因为·多消极）, вме́сто（代替）"),
            ],
            exampleRuStressed: "По́сле уро́ков мы зашли́ в кафе́ о́коло шко́лы.",
            exampleZh: "放学后我们顺路去了学校旁边的咖啡馆。",
            examTipZh: "对比 из-за（多表不良原因 + 二格）与 благодаря́（多表积极原因“多亏了” + 三格）。",
            keywords: ["二格前置词", "без", "для", "до", "после", "из-за", "около", "кроме", "у"]
        ),
        GrammarCheatCard(
            id: "prep-dative-instr",
            category: .prepositions,
            badge: "三格 · 五格 · 六格",
            titleZh: "к / по / с / пе́ред / ме́жду / о 高频辨析",
            titleRu: "Предлоги Д.п., Т.п. и П.п.",
            summaryZh: "掌握这组前置词的专属格，能直接避开 80% 语法填空失分点。",
            summaryRu: "Ключевые предлоги для дательного, творительного и предложного падежей.",
            rows: [
                GrammarCheatRow(id: "pdi-3", label: "三格专属", value: "к（朝向某人/截止某时）, по（沿着/按学科/每周）, благодаря́（多亏）"),
                GrammarCheatRow(id: "pdi-5", label: "五格高频", value: "с（和…一起）, над（在…上方）, пе́ред（在…之前）, ме́жду（在…之间）, ря́дом с（紧挨）"),
                GrammarCheatRow(id: "pdi-6", label: "六格专属", value: "о / об / о́бо（关于）, при（在…时代/附属于/在…条件下）"),
            ],
            exampleRuStressed: "По суббо́там я хожу́ к ба́бушке и гуля́ю с ней по па́рку.",
            exampleZh: "每周六我都去奶奶家，并和她在公园里散步。",
            examTipZh: "по 的三大高频义：按学科（уче́бник по хи́мии）、沿着（идти́ по у́лице）、定期（по вечера́м 每天晚上，复数三格）。",
            keywords: ["к", "по", "с", "перед", "между", "над", "при", "благодаря", "三格", "五格", "六格"]
        ),

        // MARK: - 4. 动词变位 & 体
        GrammarCheatCard(
            id: "verb-conj-1-2",
            category: .verbConjugation,
            badge: "I / II 变位",
            titleZh: "动词第一变位法 vs 第二变位法",
            titleRu: "Первое и второе спряжение глаголов",
            summaryZh: "绝大多数 -ить 动词属第二变位，其余多属第一变位；看第三人称复数（-ут/-ют vs -ат/-ят）一秒辨别。",
            summaryRu: "Глаголы на -ить (кроме брить, стелить) относятся ко II спряжению.",
            rows: [
                GrammarCheatRow(id: "v-1", label: "第一变位词尾", value: "-у/-ю, -ешь, -ет, -ем, -ете, -ут/-ют（чита́ть, писа́ть）"),
                GrammarCheatRow(id: "v-2", label: "第二变位词尾", value: "-у/-ю, -ишь, -ит, -им, -ите, -ат/-ят（говори́ть, учи́ть）"),
                GrammarCheatRow(id: "v-exc", label: "常考例外（属 II 变位）", value: "ви́деть, слы́шать, смотре́ть, держа́ть, дыша́ть, зави́сеть, терпе́ть"),
            ],
            exampleRuStressed: "Они́ хорошо́ понима́ют по-ру́сски и свобо́дно говоря́т.",
            exampleZh: "他们很懂俄语，而且说得很流利。",
            examTipZh: "高频不规则必背：хоте́ть（хочу́, хо́чешь, хо́чет, хоти́м, хоти́те, хотя́т），есть（ем, ешь, ест, еди́м, еди́те, едя́т）。",
            keywords: ["动词", "变位", "第一变位", "第二变位", "спряжение", "хотеть", "видеть", "verb"]
        ),
        GrammarCheatCard(
            id: "verb-aspect",
            category: .verbConjugation,
            badge: "未完成体 vs 完成体",
            titleZh: "动词的体（НСВ vs СВ）核心判断法",
            titleRu: "Вид глагола: несовершенный и совершенный",
            summaryZh: "未完成体（НСВ）强调过程、重复、习惯与持续时间；完成体（СВ）强调一次动作的结果与达成。",
            summaryRu: "НСВ — процесс и повторяемость; СВ — единичный результат.",
            rows: [
                GrammarCheatRow(id: "va-nsv", label: "未完成体信号词", value: "ча́сто, всегда́, ка́ждый день, до́лго, два часа́, нача́ть/продолжа́ть/ко́нчить + НСВ"),
                GrammarCheatRow(id: "va-sv", label: "完成体信号词", value: "уже́, вдруг, наконе́ц, за два часа́（两小时内完成）, успе́ть/забы́ть + СВ"),
                GrammarCheatRow(id: "va-fut", label: "将来时区别", value: "НСВ：бу́ду + 不定式；СВ：直接变位即表将来（напишу́）"),
            ],
            exampleRuStressed: "Я до́лго писа́л сочине́ние и наконе́ц написа́л его́ за час.",
            exampleZh: "我写了很久作文，终于在一小时内写完了。",
            examTipZh: "铁律：начина́ть / продолжа́ть / зака́нчивать（开始/继续/结束）后面只能接未完成体不定式！",
            keywords: ["体", "完成体", "未完成体", "НСВ", "СВ", "将来时", "вид", "aspect"]
        ),

        // MARK: - 5. 运动动词
        GrammarCheatCard(
            id: "motion-core-pairs",
            category: .motionVerbs,
            badge: "定向 vs 不定向",
            titleZh: "7 组核心运动动词对照",
            titleRu: "Глаголы движения без приставок",
            summaryZh: "定向动词表此时此刻朝单一方向移动；不定向动词表往返、多次习惯或泛指某种移动能力。",
            summaryRu: "Однонаправленное движение сейчас vs регулярное/разнонаправленное движение.",
            rows: [
                GrammarCheatRow(id: "mv-1", label: "步行 / 乘车", value: "идти́ / ходи́ть · е́хать / е́здить"),
                GrammarCheatRow(id: "mv-2", label: "跑 / 飞 / 游", value: "бежа́ть / бе́гать · лете́ть / лета́ть · плыть / пла́вать"),
                GrammarCheatRow(id: "mv-3", label: "手拿 / 领着 / 车载", value: "нести́ / носи́ть · вести́ / води́ть · везти́ / вози́ть"),
            ],
            exampleRuStressed: "Обы́чно я хожу́ в шко́лу пешко́м, но сего́дня е́ду на авто́бусе.",
            exampleZh: "通常我步行上学，但今天坐公交车去。",
            examTipZh: "过去时“去过某地（已经回来）”必须用不定向动词过去时：Вчера́ я ходи́л в кино́（= был в кино́）。",
            keywords: ["运动动词", "идти", "ходить", "ехать", "ездить", "定向", "不定向", "движения", "motion"]
        ),
        GrammarCheatCard(
            id: "motion-prefixes",
            category: .motionVerbs,
            badge: "运动动词前缀",
            titleZh: "运动动词高频空间前缀速查",
            titleRu: "Приставки глаголов движения",
            summaryZh: "定向加前缀构成完成体（прийти́），不定向加前缀构成未完成体（приходи́ть）；注意 е́здить→-езжа́ть。",
            summaryRu: "Приставка + однонаправленный = СВ; приставка + разнонаправленный = НСВ.",
            rows: [
                GrammarCheatRow(id: "mp-1", label: "при- / у-", value: "到达（прийти́/прие́хать）↔ 离开（уйти́/уе́хать）"),
                GrammarCheatRow(id: "mp-2", label: "в(о)- / вы-", value: "进入（войти́ в + 四格）↔ 出来（вы́йти из + 二格）"),
                GrammarCheatRow(id: "mp-3", label: "под(о)- / от(о)-", value: "走近（подойти́ к + 三格）↔ 走开（отойти́ от + 二格）"),
                GrammarCheatRow(id: "mp-4", label: "пере- / про- / за-", value: "穿过（перейти́）· 经过（пройти́ ми́мо）· 顺路拜访（зайти́ к）"),
            ],
            exampleRuStressed: "По доро́ге домо́й я зашёл в апте́ку и перешёл че́рез мост.",
            exampleZh: "回家路上我顺路去了药店，然后走过了桥。",
            examTipZh: "易错变化：е́здить 加前缀一律改为 -езжа́ть（приезжа́ть, уезжа́ть）；пла́вать 改为 -плыва́ть。",
            keywords: ["前缀", "прийти", "уйти", "войти", "выйти", "зайти", "перейти", "приезжать"]
        ),

        // MARK: - 6. 形动词、副动词与句型
        GrammarCheatCard(
            id: "participle-matrix",
            category: .participles,
            badge: "形动词四象限",
            titleZh: "主动/被动形动词后缀一秒识别表",
            titleRu: "Суффиксы причастий",
            summaryZh: "形动词相当于“动词变的形容词”，看后缀就能立刻判断主动/被动与现在/过去时态。",
            summaryRu: "Определение залога и времени причастия по суффиксу.",
            rows: [
                GrammarCheatRow(id: "pt-1", label: "现在时主动", value: "-ущ-/-ющ-（I 变位）· -ащ-/-ящ-（II 变位）（чита́ющий）"),
                GrammarCheatRow(id: "pt-2", label: "过去时主动", value: "-вш- / -ш-（прочита́вший, прише́дший）"),
                GrammarCheatRow(id: "pt-3", label: "现在时被动", value: "-ом-/-ем-（I 变位）· -им-（II 变位）（люби́мый）"),
                GrammarCheatRow(id: "pt-4", label: "过去时被动", value: "-нн- / -енн- / -т-（напи́санный, откры́тый）"),
            ],
            exampleRuStressed: "Кни́га, написа́нная э́тим авто́ром, ста́ла о́чень популя́рной.",
            exampleZh: "这位作者写的书变得非常受欢迎。",
            examTipZh: "形动词在句中替代 кото́рый 定语从句，词尾像形容词一样与被修饰名词保持性、数、格一致。",
            keywords: ["形动词", "主动", "被动", "ущ", "вш", "нн", "енн", "причастие", "participle"]
        ),
        GrammarCheatCard(
            id: "gerund-and-clauses",
            category: .participles,
            badge: "副动词 · 从句",
            titleZh: "副动词（Дееприча́стие）与 кото́рый / е́сли бы",
            titleRu: "Деепричастия и сложные предложения",
            summaryZh: "副动词无性数格变化，表示伴随或先发生动作，逻辑主语必须与主句主语完全一致！",
            summaryRu: "Деепричастие не изменяется и относится к тому же подлежащему, что и главный глагол.",
            rows: [
                GrammarCheatRow(id: "gc-1", label: "未完成体副动词（同时）", value: "-а / -я（чита́я, слу́шая, улыба́ясь）"),
                GrammarCheatRow(id: "gc-2", label: "完成体副动词（先完成）", value: "-в / -вши / -ши（прочита́в, верну́вшись）"),
                GrammarCheatRow(id: "gc-3", label: "кото́рый 定语从句", value: "性数跟先行词，格由从句谓语/前置词决定"),
                GrammarCheatRow(id: "gc-4", label: "虚拟条件句", value: "Е́сли бы + 过去时, ... бы + 过去时"),
            ],
            exampleRuStressed: "Зако́нчив рабо́ту, мы пошли́ в парк, кото́рый нахо́дится ря́дом.",
            exampleZh: "完成工作后，我们去了就在旁边的公园。",
            examTipZh: "高考/专四常考病句：副动词主语与主句主语不一致（如“打开窗户，风吹进来”不能用副动词）。",
            keywords: ["副动词", "который", "если бы", "定语从句", "虚拟式", "деепричастие", "从句"]
        ),
    ]

    public static func filteredCards(
        category: GrammarCheatCategory? = nil,
        query: String = ""
    ) -> [GrammarCheatCard] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let strippedQuery = RussianTextProcessor.stripAcuteAccents(from: trimmed)
        return cards.filter { card in
            if let category, card.category != category {
                return false
            }
            guard !strippedQuery.isEmpty else { return true }
            let haystack = [
                card.badge,
                card.titleZh,
                card.titleRu,
                card.summaryZh,
                card.summaryRu,
                card.exampleRuStressed,
                card.exampleZh,
                card.examTipZh,
            ] + card.keywords + card.rows.flatMap { [$0.label, $0.value] }
            return haystack.contains { item in
                let normalized = RussianTextProcessor.stripAcuteAccents(from: item.lowercased())
                return normalized.contains(strippedQuery)
            }
        }
    }

    public static func recommendedCategory(for text: String) -> GrammarCheatCategory {
        let lower = RussianTextProcessor.stripAcuteAccents(from: text.lowercased())
        if ["运动动词", "идти", "ходить", "ехать", "ездить", "прийти", "уйти", "войти", "выйти", "движен"].contains(where: { lower.contains($0) }) {
            return .motionVerbs
        }
        if ["形动词", "副动词", "который", "если бы", "причаст", "деепричаст", "定语从句", "虚拟"].contains(where: { lower.contains($0) }) {
            return .participles
        }
        if ["前置词", "предлог", "в/на", "из-за", "благодаря", "около", "через", "между", "перед", "после", "куда", "откуда"].contains(where: { lower.contains($0) }) {
            return .prepositions
        }
        if ["变位", "完成体", "未完成体", "动词", "将来时", "过去时", "спряжен", "глагол", "нсв", "св"].contains(where: { lower.contains($0) }) {
            return .verbConjugation
        }
        if ["形容词", "代词", "物主", "прилагат", "местоимен", "его", "него"].contains(where: { lower.contains($0) }) {
            return .adjectives
        }
        return .nounCases
    }
}
