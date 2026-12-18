import Foundation

public enum InflectionDrillCategory: String, CaseIterable, Identifiable, Sendable {
    case nounCases
    case adjectiveAgreement
    case verbConjugation
    case verbAspects

    public var id: String { rawValue }

    public func title(ru: Bool) -> String {
        switch self {
        case .nounCases: return ru ? "6 падежей сущ." : "名词六格变格"
        case .adjectiveAgreement: return ru ? "Прилагательные" : "形容词性数格"
        case .verbConjugation: return ru ? "Спряжение глаголов" : "动词人称变位"
        case .verbAspects: return ru ? "Виды глагола" : "动词体配对"
        }
    }

    public var symbol: String {
        switch self {
        case .nounCases: return "tablecells.fill"
        case .adjectiveAgreement: return "textformat.abc"
        case .verbConjugation: return "arrow.triangle.2.circlepath"
        case .verbAspects: return "checkmark.arrow.trianglehead.counterclockwise"
        }
    }
}

public struct InflectionDrillItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let category: InflectionDrillCategory
    public let promptRu: String
    public let promptZh: String
    public let targetHintZh: String
    public let options: [String]
    public let correctIndex: Int
    public let completeSentenceRu: String
    public let ruleZh: String

    public init(
        id: String,
        category: InflectionDrillCategory,
        promptRu: String,
        promptZh: String,
        targetHintZh: String,
        options: [String],
        correctIndex: Int,
        completeSentenceRu: String,
        ruleZh: String
    ) {
        self.id = id
        self.category = category
        self.promptRu = promptRu
        self.promptZh = promptZh
        self.targetHintZh = targetHintZh
        self.options = options
        self.correctIndex = correctIndex
        self.completeSentenceRu = completeSentenceRu
        self.ruleZh = ruleZh
    }
}

/// 32 original, stress-verified Russian inflection & conjugation drill questions
/// covering noun cases (1–6), adjective agreement, verb conjugation (I/II), and verb aspects.
public enum RussianInflectionDrillEngine {
    public static func drills(for category: InflectionDrillCategory? = nil) -> [InflectionDrillItem] {
        guard let category else { return allDrills }
        return allDrills.filter { $0.category == category }
    }

    public static let allDrills: [InflectionDrillItem] = [
        // MARK: - 1. 名词六格变格 (8题)
        .init(
            id: "nc-1", category: .nounCases,
            promptRu: "Я живу́ в ___ (Москва́).",
            promptZh: "我住在莫斯科。",
            targetHintZh: "第六格（前置格 · 表地点）",
            options: ["Москвы́", "Москве́", "Москву́", "Москво́й"],
            correctIndex: 1,
            completeSentenceRu: "Я живу́ в Москве́.",
            ruleZh: "阴性以 -а 结尾的名词（Москва）在第六格（в + 地点）变词尾为 -е → Москве́。"
        ),
        .init(
            id: "nc-2", category: .nounCases,
            promptRu: "У меня́ нет ___ (вре́мя).",
            promptZh: "我没有时间。",
            targetHintZh: "第二格（属格 · нет + 二格）",
            options: ["вре́мя", "вре́мени", "вре́менем", "вре́мен"],
            correctIndex: 1,
            completeSentenceRu: "У меня́ нет вре́мени.",
            ruleZh: "中性以 -мя 结尾的特殊名词（время, имя）第二格词干加 -ен- 并变词尾为 -и → вре́мени。"
        ),
        .init(
            id: "nc-3", category: .nounCases,
            promptRu: "Я звоню́ ___ (друг) ка́ждый ве́чер.",
            promptZh: "我每天晚上给朋友打电话。",
            targetHintZh: "第三格（与格 · звонить кому）",
            options: ["дру́га", "дру́гу", "дру́гом", "о дру́ге"],
            correctIndex: 1,
            completeSentenceRu: "Я звоню́ дру́гу ка́ждый ве́чер.",
            ruleZh: "阳性硬辅音结尾名词（друг）第三格直接加 -у → дру́гу。"
        ),
        .init(
            id: "nc-4", category: .nounCases,
            promptRu: "Я чита́ю интере́сную ___ (кни́га).",
            promptZh: "我在读一本有趣的书。",
            targetHintZh: "第四格（宾格 · 直接宾语）",
            options: ["кни́га", "кни́ги", "кни́гу", "кни́гой"],
            correctIndex: 2,
            completeSentenceRu: "Я чита́ю интере́сную кни́гу.",
            ruleZh: "阴性以 -а 结尾名词（книга）在第四格变词尾为 -у → кни́гу。"
        ),
        .init(
            id: "nc-5", category: .nounCases,
            promptRu: "Анто́н пьёт чай с ___ (лимо́н).",
            promptZh: "安东喝柠檬茶。",
            targetHintZh: "第五格（工具格 · с + 五格）",
            options: ["лимо́на", "лимо́ну", "лимо́ном", "лимо́не"],
            correctIndex: 2,
            completeSentenceRu: "Анто́н пьёт чай с лимо́ном.",
            ruleZh: "阳性硬辅音结尾名词（лимон）第五格加 -ом → лимо́ном。"
        ),
        .init(
            id: "nc-6", category: .nounCases,
            promptRu: "В э́том го́роде мно́го ___ (музе́й).",
            promptZh: "这座城市里有很多博物馆。",
            targetHintZh: "复数第二格（много + 复二）",
            options: ["музе́и", "музе́ев", "музе́ям", "музе́ях"],
            correctIndex: 1,
            completeSentenceRu: "В э́том го́роде мно́го музе́ев.",
            ruleZh: "阳性以 -й 结尾的名词（музей）复数第二格变为 -ев → музе́ев。"
        ),
        .init(
            id: "nc-7", category: .nounCases,
            promptRu: "Студе́нты гуля́ют по ___ (пло́щадь).",
            promptZh: "学生们在广场上漫步。",
            targetHintZh: "第三格（по + 三格 · 阴性软辅音）",
            options: ["пло́щаде", "пло́щади", "пло́щадью", "пло́щадь"],
            correctIndex: 1,
            completeSentenceRu: "Студе́нты гуля́ют по пло́щади.",
            ruleZh: "阴性以 -ь 结尾的名词（площадь）在第二、三、六格单数统一变为 -и → пло́щади。"
        ),
        .init(
            id: "nc-8", category: .nounCases,
            promptRu: "Мы часто говори́м о ___ (Росси́я).",
            promptZh: "我们经常谈论俄罗斯。",
            targetHintZh: "第六格（о + 六格 · -ия 结尾）",
            options: ["Росси́е", "Росси́и", "Росси́ю", "Росси́ей"],
            correctIndex: 1,
            completeSentenceRu: "Мы ча́сто говори́м о Росси́и.",
            ruleZh: "以 -ия 结尾的阴性名词（Россия, аудитория）第六格变为 -ии，而非 -ие → Росси́и。"
        ),

        // MARK: - 2. 形容词性数格配合 (8题)
        .init(
            id: "adj-1", category: .adjectiveAgreement,
            promptRu: "Мы у́чимся в ___ (но́вый) университе́те.",
            promptZh: "我们在新大学学习。",
            targetHintZh: "阳性第六格（в + 六格）",
            options: ["но́вом", "но́вого", "но́вому", "но́вым"],
            correctIndex: 0,
            completeSentenceRu: "Мы у́чимся в но́вом университе́те.",
            ruleZh: "阳性/中性硬变化形容词第六格词尾为 -ом → но́вом университе́те。"
        ),
        .init(
            id: "adj-2", category: .adjectiveAgreement,
            promptRu: "Я люблю́ гуля́ть по ___ (Кра́сная) пло́щади.",
            promptZh: "我喜欢在红场散步。",
            targetHintZh: "阴性第三格（по + 三格）",
            options: ["Кра́сную", "Кра́сной", "Кра́сная", "Кра́сные"],
            correctIndex: 1,
            completeSentenceRu: "Я люблю́ гуля́ть по Кра́сной пло́щади.",
            ruleZh: "阴性硬变化形容词在第二、三、五、六格单数词尾均为 -ой → Кра́сной。"
        ),
        .init(
            id: "adj-3", category: .adjectiveAgreement,
            promptRu: "У меня́ есть два ___ (хоро́ший) дру́га.",
            promptZh: "我有两个好朋友。",
            targetHintZh: "阳性名词复数二格（два + 形容词复二）",
            options: ["хоро́шего", "хоро́ших", "хоро́шим", "хоро́шие"],
            correctIndex: 1,
            completeSentenceRu: "У меня́ есть два хоро́ших дру́га.",
            ruleZh: "阳性/中性名词前用 два/три/четыре 时，修饰它的形容词用复数第二格 → хоро́ших дру́га。"
        ),
        .init(
            id: "adj-4", category: .adjectiveAgreement,
            promptRu: "Она́ купи́ла ___ (си́ний) пла́тье.",
            promptZh: "她买了一条蓝色的连衣裙。",
            targetHintZh: "中性单数第四格（软变化形容词）",
            options: ["си́ний", "си́няя", "си́нее", "си́ние"],
            correctIndex: 2,
            completeSentenceRu: "Она́ купи́ла си́нее пла́тье.",
            ruleZh: "платье 为中性名词，软变化形容词 синий 的中性第一/四格为 -ее → си́нее。"
        ),
        .init(
            id: "adj-5", category: .adjectiveAgreement,
            promptRu: "Я встре́тил ___ (ста́рый) преподава́теля.",
            promptZh: "我遇见了那位老教授。",
            targetHintZh: "阳性动物名词第四格（同第二格）",
            options: ["ста́рый", "ста́рого", "ста́рому", "ста́рым"],
            correctIndex: 1,
            completeSentenceRu: "Я встре́тил ста́рого преподава́теля.",
            ruleZh: "阳性动物名词单数第四格同第二格，形容词随之变为 -ого → ста́рого。"
        ),
        .init(
            id: "adj-6", category: .adjectiveAgreement,
            promptRu: "Мы пьём чай с ___ (све́жий) мёдом.",
            promptZh: "我们喝配新鲜蜂蜜的茶。",
            targetHintZh: "阳性第五格（ж 后不写 ы 写 и）",
            options: ["све́жым", "све́жим", "све́жего", "све́жем"],
            correctIndex: 1,
            completeSentenceRu: "Мы пьём чай со све́жим мёдом.",
            ruleZh: "俄语正字法：г, к, х, ж, ч, ш, щ 后不写 ы 而写 и，故第五格为 све́жим。"
        ),
        .init(
            id: "adj-7", category: .adjectiveAgreement,
            promptRu: "В библиоте́ке мно́го ___ (ру́сский) книг.",
            promptZh: "图书馆里有很多俄语书。",
            targetHintZh: "复数第二格（много + 复二）",
            options: ["ру́сские", "ру́сских", "ру́сским", "ру́сскими"],
            correctIndex: 1,
            completeSentenceRu: "В библиоте́ке мно́го ру́сских книг.",
            ruleZh: "к 后正字法写 и，复数第二格词尾为 -их → ру́сских книг。"
        ),
        .init(
            id: "adj-8", category: .adjectiveAgreement,
            promptRu: "Нам нра́вится ___ (зи́мний) о́тдых.",
            promptZh: "我们喜欢冬季休假。",
            targetHintZh: "阳性单数第一格（软变化形容词）",
            options: ["зи́мный", "зи́мний", "зи́мняя", "зи́мнее"],
            correctIndex: 1,
            completeSentenceRu: "Нам нра́вится зи́мний о́тдых.",
            ruleZh: "отдых 为阳性名词，软变化形容词 зимний 保持词尾 -ий → зи́мний。"
        ),

        // MARK: - 3. 动词人称变位 (8题)
        .init(
            id: "vc-1", category: .verbConjugation,
            promptRu: "Они́ хорошо́ ___ (говори́ть) по-ру́сски.",
            promptZh: "他们俄语说得很好。",
            targetHintZh: "第二变位法 · 第三人称复数 (они)",
            options: ["гово́рят", "говоря́т", "гово́рют", "говори́т"],
            correctIndex: 1,
            completeSentenceRu: "Они́ хорошо́ говоря́т по-ру́сски.",
            ruleZh: "говорить 属第二变位法，они 词尾为 -ят，且重音在词尾 → говоря́т。"
        ),
        .init(
            id: "vc-2", category: .verbConjugation,
            promptRu: "Я ___ (писа́ть) письмо́ дру́гу.",
            promptZh: "我正在给朋友写信。",
            targetHintZh: "第一人称单数 (я) · 辅音交替 с→ш",
            options: ["писа́ю", "пишу́", "пи́шу", "пише́шь"],
            correctIndex: 1,
            completeSentenceRu: "Я пишу́ письмо́ дру́гу.",
            ruleZh: "писать 变位时全人称发生辅音交替 с→ш：я пишу́, ты пи́шешь, они́ пи́шут。"
        ),
        .init(
            id: "vc-3", category: .verbConjugation,
            promptRu: "Ты ___ (хоте́ть) пойти́ в кино́?",
            promptZh: "你想去看电影吗？",
            targetHintZh: "混合变位动词 · 第二人称单数 (ты)",
            options: ["хо́тишь", "хо́чешь", "хоти́шь", "хоте́ешь"],
            correctIndex: 1,
            completeSentenceRu: "Ты хо́чешь пойти́ в кино́?",
            ruleZh: "хотеть 单数按第一变位（хочу́, хо́чешь, хо́чет），复数按第二变位（хоти́м, хоти́те, хотя́т）。"
        ),
        .init(
            id: "vc-4", category: .verbConjugation,
            promptRu: "Мы ___ (жить) недалеко́ от це́нтра.",
            promptZh: "我们住在离市中心不远的地方。",
            targetHintZh: "第一人称复数 (мы) · 增音 в",
            options: ["жиём", "живём", "жи́вим", "живе́те"],
            correctIndex: 1,
            completeSentenceRu: "Мы живём недалеко́ от це́нтра.",
            ruleZh: "жить 变位时词干增音 в：я живу́, ты живёшь, мы живём。"
        ),
        .init(
            id: "vc-5", category: .verbConjugation,
            promptRu: "Вы ___ (любить) ру́сскую му́зыку?",
            promptZh: "您喜欢俄罗斯音乐吗？",
            targetHintZh: "第二人称复数 (вы) · 第二变位法",
            options: ["лю́бите", "лю́бят", "люблю́", "лю́бете"],
            correctIndex: 0,
            completeSentenceRu: "Вы лю́бите ру́сскую му́зыку?",
            ruleZh: "любить 仅在第一人称单数增音 л（люблю́），其余人称直接按第二变位：вы лю́бите。"
        ),
        .init(
            id: "vc-6", category: .verbConjugation,
            promptRu: "Он не ___ (мочь) прийти́ сего́дня.",
            promptZh: "他今天来不了。",
            targetHintZh: "第三人称单数 (он) · 辅音交替 г→ж",
            options: ["мо́гет", "мо́жет", "можи́т", "мо́гут"],
            correctIndex: 1,
            completeSentenceRu: "Он не мо́жет прийти́ сего́дня.",
            ruleZh: "мочь 在 я/они 用 г（могу́, мо́гут），在 ты/он/мы/вы 交替为 ж（мо́жешь, мо́жет）。"
        ),
        .init(
            id: "vc-7", category: .verbConjugation,
            promptRu: "Студе́нты ___ (занима́ться) в библиоте́ке.",
            promptZh: "学生们在图书馆自习。",
            targetHintZh: "反身动词 · 第三人称复数 (они)",
            options: ["занима́ются", "занима́ються", "занима́емся", "занима́ется"],
            correctIndex: 0,
            completeSentenceRu: "Студе́нты занима́ются в библиоте́ке.",
            ruleZh: "陈述式第三人称反身动词用 -тся（无 ь），不定式才用 -ться。"
        ),
        .init(
            id: "vc-8", category: .verbConjugation,
            promptRu: "Я ___ (давать) тебе́ свой слова́рь.",
            promptZh: "我把我的词典借给你。",
            targetHintZh: "含后缀 -ва- 动词 · 第一人称单数 (я)",
            options: ["дава́ю", "даю́", "дам", "даёшь"],
            correctIndex: 1,
            completeSentenceRu: "Я даю́ тебе́ свой слова́рь.",
            ruleZh: "давать/вставать/узнавать 等动词现在时变位时脱落 -ва- → я даю́, ты даёшь。"
        ),

        // MARK: - 4. 动词体配对 (8题)
        .init(
            id: "va-1", category: .verbAspects,
            promptRu: "Вчера́ я наконе́ц ___ (чита́ть / прочита́ть) э́тот рома́н.",
            promptZh: "昨天我终于读完了这本小说。",
            targetHintZh: "强调结果完成 → 完成体",
            options: ["чита́л", "прочита́л", "бу́ду чита́ть", "чита́ю"],
            correctIndex: 1,
            completeSentenceRu: "Вчера́ я наконе́ц прочита́л э́тот рома́н.",
            ruleZh: "наконец（终于）强调动作达到圆满结果，必须使用完成体 прочита́л。"
        ),
        .init(
            id: "va-2", category: .verbAspects,
            promptRu: "Ка́ждое у́тро она́ ___ (покупа́ть / купи́ть) све́жий хлеб.",
            promptZh: "每天早上她都买新鲜面包。",
            targetHintZh: "重复习惯动作 → 未完成体",
            options: ["ку́пит", "покупа́ет", "купи́ла", "покупа́ла бы"],
            correctIndex: 1,
            completeSentenceRu: "Ка́ждое у́тро она́ покупа́ет све́жий хлеб.",
            ruleZh: "каждое утро（每天早上）表示周期性重复动作，一律使用未完成体 покупа́ет。"
        ),
        .init(
            id: "va-3", category: .verbAspects,
            promptRu: "Он ___ (писа́ть / написа́ть) сочине́ние це́лых два часа́.",
            promptZh: "他写作文足足写了两个小时。",
            targetHintZh: "强调持续过程（два часа）→ 未完成体",
            options: ["написа́л", "писа́л", "напи́шет", "пи́шет"],
            correctIndex: 1,
            completeSentenceRu: "Он писа́л сочине́ние це́лых два часа́.",
            ruleZh: "不带 за 的时间段（целых два часа）强调过程持续，用未完成体 писа́л；若说 за два часа（在两小时内写完）才用完成体。"
        ),
        .init(
            id: "va-4", category: .verbAspects,
            promptRu: "За́втра я обяза́тельно ___ (звони́ть / позвони́ть) тебе́.",
            promptZh: "明天我一定给你打电话。",
            targetHintZh: "一次性确定的将来结果 → 完成体将来时",
            options: ["звоню́", "позвоню́", "бу́ду звони́ть", "звони́л"],
            correctIndex: 1,
            completeSentenceRu: "За́втра я обяза́тельно позвоню́ тебе́.",
            ruleZh: "обязательно 强调完成一次具体动作，使用完成体简单将来时 позвоню́。"
        ),
        .init(
            id: "va-5", category: .verbAspects,
            promptRu: "动词 «брать»（拿，未完成体）对应的完成体是？",
            promptZh: "选出异根动词体配对",
            targetHintZh: "高频异根动词体",
            options: ["побра́ть", "взять", "собра́ть", "прибра́ть"],
            correctIndex: 1,
            completeSentenceRu: "брать（未）— взять（完）：Я взял кни́гу.",
            ruleZh: "брать — взять 是俄语最核心的异根动词体配对之一，必须牢记。"
        ),
        .init(
            id: "va-6", category: .verbAspects,
            promptRu: "动词 «говори́ть»（说，未完成体）对应的完成体是？",
            promptZh: "选出异根动词体配对",
            targetHintZh: "高频异根动词体",
            options: ["поговори́ть", "сказа́ть", "выговори́ть", "разговори́ться"],
            correctIndex: 1,
            completeSentenceRu: "говори́ть（未）— сказа́ть（完）：Он сказа́л пра́вду.",
            ruleZh: "говорить 的纯粹完成体配对是 сказать（说出某句话）；поговорить 意为“聊一会儿”。"
        ),
        .init(
            id: "va-7", category: .verbAspects,
            promptRu: "Не ___ (открыва́ть / откры́ть) окно́, здесь хо́лодно!",
            promptZh: "别开窗户，这儿很冷！",
            targetHintZh: "否定命令式（禁止动作）→ 未完成体",
            options: ["откро́й", "открыва́й", "откры́л", "откро́ешь"],
            correctIndex: 1,
            completeSentenceRu: "Не открыва́й окно́, здесь хо́лодно!",
            ruleZh: "俄语否定命令式表示禁止或劝阻时，通常使用未完成体命令式：Не открыва́й!"
        ),
        .init(
            id: "va-8", category: .verbAspects,
            promptRu: "Мы ___ (реша́ть / реши́ть) э́ту зада́чу за де́сять мину́т.",
            promptZh: "我们在十分钟内解出了这道题。",
            targetHintZh: "за + 时间段（在……内完成）→ 完成体",
            options: ["реша́ли", "реши́ли", "реша́ем", "бу́дем реша́ть"],
            correctIndex: 1,
            completeSentenceRu: "Мы реши́ли э́ту зада́чу за де́сять мину́т.",
            ruleZh: "前置词 за + 第四格时间段专门搭配完成体，强调在限定时间内达成结果。"
        )
    ]
}
