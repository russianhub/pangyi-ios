import Foundation

public struct DailyRussianWord: Identifiable, Sendable, Hashable {
    public let id: String
    public let russianStressed: String
    public let posTag: String
    public let level: String
    public let meaningZh: String
    public let meaningRu: String
    public let exampleRuStressed: String
    public let exampleZh: String
    public let memoryTipZh: String

    public init(
        id: String,
        russianStressed: String,
        posTag: String,
        level: String,
        meaningZh: String,
        meaningRu: String,
        exampleRuStressed: String,
        exampleZh: String,
        memoryTipZh: String
    ) {
        self.id = id
        self.russianStressed = russianStressed
        self.posTag = posTag
        self.level = level
        self.meaningZh = meaningZh
        self.meaningRu = meaningRu
        self.exampleRuStressed = exampleRuStressed
        self.exampleZh = exampleZh
        self.memoryTipZh = memoryTipZh
    }

    public var plainRussian: String {
        RussianTextProcessor.stripAcuteAccents(from: russianStressed)
    }

    public var plainExample: String {
        RussianTextProcessor.stripAcuteAccents(from: exampleRuStressed)
    }
}

public enum DailyStudySpotlight {
    public static let words: [DailyRussianWord] = [
        DailyRussianWord(
            id: "dw-vdohnovenie",
            russianStressed: "вдохнове́ние",
            posTag: "名·中",
            level: "B1",
            meaningZh: "灵感；鼓舞",
            meaningRu: "творческий подъём",
            exampleRuStressed: "У́тренняя прогу́лка дари́т мне вдохнове́ние.",
            exampleZh: "晨间散步带给我灵感。",
            memoryTipZh: "词根 дух（精神/气息）+ в-（吸入）→ 吸进一口精神气 = 灵感。"
        ),
        DailyRussianWord(
            id: "dw-terpenie",
            russianStressed: "терпе́ние",
            posTag: "名·中",
            level: "A2",
            meaningZh: "耐心；忍耐",
            meaningRu: "способность спокойно ждать",
            exampleRuStressed: "В изуче́нии языка́ гла́вное — терпе́ние и пра́ктика.",
            exampleZh: "学语言最重要的是耐心和练习。",
            memoryTipZh: "对应动词 терпе́ть（忍耐/属 II 变位例外），重音落在 -е́-。"
        ),
        DailyRussianWord(
            id: "dw-uyut",
            russianStressed: "ую́т",
            posTag: "名·阳",
            level: "A2",
            meaningZh: "舒适；温馨感",
            meaningRu: "теплота и комфорт дома",
            exampleRuStressed: "В э́том ма́леньком кафе́ цари́т дома́шний ую́т.",
            exampleZh: "这家小咖啡馆里洋溢着家的温馨。",
            memoryTipZh: "形容词 ую́тный（温馨舒适的），常形容房间、咖啡馆、夜晚。"
        ),
        DailyRussianWord(
            id: "dw-vozmozhnost",
            russianStressed: "возмо́жность",
            posTag: "名·阴",
            level: "A2",
            meaningZh: "机会；可能性",
            meaningRu: "условие для действия",
            exampleRuStressed: "Не упусти́ э́ту замеча́тельную возмо́жность!",
            exampleZh: "别错过这个绝佳的机会！",
            memoryTipZh: "高频固定搭配：име́ть возмо́жность + 不定式（有机会做某事）。"
        ),
        DailyRussianWord(
            id: "dw-vpechatlenie",
            russianStressed: "впечатле́ние",
            posTag: "名·中",
            level: "B1",
            meaningZh: "印象；观感",
            meaningRu: "образ, оставленный в душе",
            exampleRuStressed: "Пое́здка произвела́ на нас си́льное впечатле́ние.",
            exampleZh: "这次旅行给我们留下了深刻的印象。",
            memoryTipZh: "高考必背搭配：произвести́ впечатле́ние на кого́（给某人留下印象）。"
        ),
        DailyRussianWord(
            id: "dw-otnoshenie",
            russianStressed: "отноше́ние",
            posTag: "名·中",
            level: "B1",
            meaningZh: "态度；关系",
            meaningRu: "связь или взгляд на что-либо",
            exampleRuStressed: "Серьёзное отноше́ние к де́лу прино́сит успе́х.",
            exampleZh: "认真对待事情会带来成功。",
            memoryTipZh: "接前置词 к + 三格（对…的态度）；复数 отноше́ния 表“人际关系”。"
        ),
        DailyRussianWord(
            id: "dw-staratsya",
            russianStressed: "стара́ться",
            posTag: "动·未",
            level: "A2",
            meaningZh: "努力；尽量",
            meaningRu: "прилагать усилия",
            exampleRuStressed: "Я стара́юсь говори́ть по-ру́сски ка́ждый день.",
            exampleZh: "我努力每天都说俄语。",
            memoryTipZh: "完成体为 постара́ться；后面直接接动词不定式（努力做某事）。"
        ),
        DailyRussianWord(
            id: "dw-uveren",
            russianStressed: "уве́рен",
            posTag: "短形",
            level: "A2",
            meaningZh: "确信；有把握",
            meaningRu: "не сомневающийся в чём-либо",
            exampleRuStressed: "Я уве́рен, что мы справи́мся с экза́меном.",
            exampleZh: "我确信我们能拿下考试。",
            memoryTipZh: "短尾变性数：уве́рен（阳）/ уве́рена（阴）/ уве́рены（复），接 в + 六格。"
        ),
        DailyRussianWord(
            id: "dw-sovremenniy",
            russianStressed: "совреме́нный",
            posTag: "形",
            level: "B1",
            meaningZh: "现代的；当代的",
            meaningRu: "относящийся к настоящему времени",
            exampleRuStressed: "Мы люби́м совреме́нную ру́сскую му́зыку.",
            exampleZh: "我们喜欢现代俄罗斯音乐。",
            memoryTipZh: "со-（同）+ вре́мя（时间）→ 同一时代的 = 现代的，注意双 н。"
        ),
        DailyRussianWord(
            id: "dw-udovolstvie",
            russianStressed: "удово́льствие",
            posTag: "名·中",
            level: "A2",
            meaningZh: "乐趣；愉快",
            meaningRu: "чувство радости и приятности",
            exampleRuStressed: "С удово́льствием помогу́ тебе́ с перево́дом!",
            exampleZh: "我很乐意帮你翻译！",
            memoryTipZh: "口语满分回应：С удово́льствием!（乐意之至 / 非常愿意！）。"
        ),
        DailyRussianWord(
            id: "dw-privychka",
            russianStressed: "привы́чка",
            posTag: "名·阴",
            level: "A2",
            meaningZh: "习惯",
            meaningRu: "сложившийся способ поведения",
            exampleRuStressed: "Чте́ние пе́ред сном — о́чень поле́зная привы́чка.",
            exampleZh: "睡前阅读是一个非常有用的习惯。",
            memoryTipZh: "对应动词 привы́кнуть к чему́（习惯于某事），接前置词 к + 三格。"
        ),
        DailyRussianWord(
            id: "dw-doverie",
            russianStressed: "дове́рие",
            posTag: "名·中",
            level: "B1",
            meaningZh: "信任；信赖",
            meaningRu: "уверенность в честности другого",
            exampleRuStressed: "Настоя́щая дру́жба стро́ится на дове́рии.",
            exampleZh: "真正的友谊建立在信任之上。",
            memoryTipZh: "以 -ие 结尾的中性名词，六格词尾为 -ии（на дове́рии）。"
        ),
        DailyRussianWord(
            id: "dw-nadezhda",
            russianStressed: "наде́жда",
            posTag: "名·阴",
            level: "A2",
            meaningZh: "希望；期盼",
            meaningRu: "вера в хорошее будущее",
            exampleRuStressed: "Мы не теря́ем наде́жды на хоро́шую пого́ду.",
            exampleZh: "我们没有放弃对好天气的希望。",
            memoryTipZh: "动词 наде́яться на кого́/что（希望/指望），接前置词 на + 四格。"
        ),
        DailyRussianWord(
            id: "dw-sravnivat",
            russianStressed: "сра́внивать",
            posTag: "动·未",
            level: "B1",
            meaningZh: "比较；对比",
            meaningRu: "сопоставлять предметы",
            exampleRuStressed: "Поле́зно сра́внивать ру́сский и кита́йский языки́.",
            exampleZh: "对比俄语和汉语很有帮助。",
            memoryTipZh: "完成体为 сравни́ть；固定句式：по сравне́нию с + 五格（与…相比）。"
        ),
        DailyRussianWord(
            id: "dw-blagodarit",
            russianStressed: "благодари́ть",
            posTag: "动·未",
            level: "A2",
            meaningZh: "感谢",
            meaningRu: "выражать признательность",
            exampleRuStressed: "Благодарю́ вас за тёплый приём и по́мощь.",
            exampleZh: "感谢您的热情接待与帮助。",
            memoryTipZh: "语法铁律：благодари́ть кого́（四格）за что（四格）；千万别误用三格！"
        ),
        DailyRussianWord(
            id: "dw-izuchat",
            russianStressed: "изуча́ть",
            posTag: "动·未",
            level: "A1",
            meaningZh: "系统学习；研究",
            meaningRu: "глубоко осваивать предмет",
            exampleRuStressed: "Я изуча́ю ру́сский язы́к и культу́ру Росси́и.",
            exampleZh: "我正在系统学习俄语和俄罗斯文化。",
            memoryTipZh: "辨析：учи́ться（在哪上学，无直接宾语）vs изуча́ть что（学某门学科）。"
        ),
        DailyRussianWord(
            id: "dw-uspevat",
            russianStressed: "успева́ть",
            posTag: "动·未",
            level: "A2",
            meaningZh: "来得及；赶上",
            meaningRu: "делать что-то вовремя",
            exampleRuStressed: "Мы успева́ем на после́дний по́езд!",
            exampleZh: "我们赶得上最后一班火车！",
            memoryTipZh: "完成体 успе́ть（赶上了），常接不定式或 на + 四格。"
        ),
        DailyRussianWord(
            id: "dw-mechtat",
            russianStressed: "мечта́ть",
            posTag: "动·未",
            level: "A2",
            meaningZh: "梦想；憧憬",
            meaningRu: "сильно желать чего-то прекрасного",
            exampleRuStressed: "Она́ мечта́ет уви́деть о́зеро Байка́л зимо́й.",
            exampleZh: "她梦想在冬天亲眼看看贝加尔湖。",
            memoryTipZh: "固定搭配：мечта́ть о ком/чём（六格）或接动词不定式。"
        ),
        DailyRussianWord(
            id: "dw-iskrenniy",
            russianStressed: "и́скренний",
            posTag: "形",
            level: "B2",
            meaningZh: "真诚的；由衷的",
            meaningRu: "честный и откровенный",
            exampleRuStressed: "Спаси́бо за и́скренний сове́т и подде́ржку.",
            exampleZh: "谢谢你真诚的建议与支持。",
            memoryTipZh: "软辅音形容词词尾 -ий，复数和间接格常出现 -я-/-е-。"
        ),
        DailyRussianWord(
            id: "dw-reshenie",
            russianStressed: "реше́ние",
            posTag: "名·中",
            level: "A2",
            meaningZh: "决定；解法",
            meaningRu: "вывод или ответ на задачу",
            exampleRuStressed: "Приня́ть пра́вильное реше́ние быва́ет нелегко́.",
            exampleZh: "做出正确的决定有时并不容易。",
            memoryTipZh: "黄金搭配：принима́ть / приня́ть реше́ние（做决定）。"
        ),
        DailyRussianWord(
            id: "dw-zabotitsya",
            russianStressed: "забо́титься",
            posTag: "动·未",
            level: "B1",
            meaningZh: "关心；照顾",
            meaningRu: "проявлять внимание и уход",
            exampleRuStressed: "Ва́жно забо́титься о здоро́вье и хоро́шем сне.",
            exampleZh: "关心健康和优质睡眠很重要。",
            memoryTipZh: "固定支配：забо́титься о ком/о чём（第六格）。"
        ),
        DailyRussianWord(
            id: "dw-podrobno",
            russianStressed: "подро́бно",
            posTag: "副",
            level: "B1",
            meaningZh: "详细地",
            meaningRu: "со всеми деталями",
            exampleRuStressed: "Преподава́тель подро́бно объясни́л э́то пра́вило.",
            exampleZh: "老师详细讲解了这条规则。",
            memoryTipZh: "对应形容词 подро́бный（详细的），高考阅读常见词。"
        ),
        DailyRussianWord(
            id: "dw-sobytie",
            russianStressed: "собы́тие",
            posTag: "名·中",
            level: "B1",
            meaningZh: "事件；大事",
            meaningRu: "важный факт или происшествие",
            exampleRuStressed: "Э́тот конце́рт стал гла́вным собы́тием ме́сяца.",
            exampleZh: "这场音乐会成了本月的头等大事。",
            memoryTipZh: "六格词尾为 -ии（о собы́тии）；不要与 со-бы́ть 的普通存在混。"
        ),
        DailyRussianWord(
            id: "dw-gorditsya",
            russianStressed: "горди́ться",
            posTag: "动·未",
            level: "B1",
            meaningZh: "以…为自豪",
            meaningRu: "испытывать чувство гордости",
            exampleRuStressed: "Мы горди́мся твои́ми успе́хами в учёбе!",
            exampleZh: "我们为你学业上的进步感到自豪！",
            memoryTipZh: "高考必考五格动词：горди́ться кем/чем（第五格）。"
        ),
    ]

    private static let fallbackWord = DailyRussianWord(
        id: "dw-fallback-privet",
        russianStressed: "приве́т",
        posTag: "叹",
        level: "A1",
        meaningZh: "你好；嗨",
        meaningRu: "приветствие",
        exampleRuStressed: "Приве́т! Как дела́?",
        exampleZh: "你好！最近怎么样？",
        memoryTipZh: "俄语日常问候高频词，重音在第二音节 е́ 上。"
    )

    public static func wordOfDay(for date: Date = Date(), offset: Int = 0, calendar: Calendar = .current) -> DailyRussianWord {
        guard !words.isEmpty else {
            return fallbackWord
        }
        let dayIndex = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        let year = calendar.component(.year, from: date)
        let raw = (year * 366 + dayIndex + offset) % words.count
        let safeIndex = (raw + words.count) % words.count
        return words[safeIndex]
    }
}
