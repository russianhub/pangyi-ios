import Foundation

public struct DialectNote: Identifiable, Equatable, Sendable {
    public let id: String
    public let regionZh: String
    public let regionRu: String
    public let featureZh: String
    public let featureRu: String
    public let sampleWord: String
    public let standardNoteZh: String
    public let dialectNoteZh: String

    public init(
        id: String,
        regionZh: String,
        regionRu: String,
        featureZh: String,
        featureRu: String,
        sampleWord: String,
        standardNoteZh: String,
        dialectNoteZh: String
    ) {
        self.id = id
        self.regionZh = regionZh
        self.regionRu = regionRu
        self.featureZh = featureZh
        self.featureRu = featureRu
        self.sampleWord = sampleWord
        self.standardNoteZh = standardNoteZh
        self.dialectNoteZh = dialectNoteZh
    }
}


public struct TypingEvaluation: Equatable, Sendable {
    public let matchedPrefixCount: Int
    public let totalTargetCount: Int
    public let accuracyPercent: Int
    public let isComplete: Bool

    public init(matchedPrefixCount: Int, totalTargetCount: Int, accuracyPercent: Int, isComplete: Bool) {
        self.matchedPrefixCount = matchedPrefixCount
        self.totalTargetCount = totalTargetCount
        self.accuracyPercent = accuracyPercent
        self.isComplete = isComplete
    }
}

public struct CursiveConfusionPair: Identifiable, Equatable, Sendable {
    public let id: String
    public let printLetter: String
    public let cursiveLookalike: String
    public let noteZh: String
    public let noteRu: String

    public init(id: String, printLetter: String, cursiveLookalike: String, noteZh: String, noteRu: String) {
        self.id = id
        self.printLetter = printLetter
        self.cursiveLookalike = cursiveLookalike
        self.noteZh = noteZh
        self.noteRu = noteRu
    }
}

public struct SurnameTransliteration: Identifiable, Equatable, Sendable {
    public let id: String
    public let hanzi: String
    public let pinyin: String
    public let russian: String

    public init(id: String, hanzi: String, pinyin: String, russian: String) {
        self.id = id
        self.hanzi = hanzi
        self.pinyin = pinyin
        self.russian = russian
    }
}

public struct PhoneticRuleExample: Identifiable, Equatable, Sendable {
    public let id: String
    public let word: String
    public let ipa: String
    public let ruleZh: String
    public let ruleRu: String

    public init(id: String, word: String, ipa: String, ruleZh: String, ruleRu: String) {
        self.id = id
        self.word = word
        self.ipa = ipa
        self.ruleZh = ruleZh
        self.ruleRu = ruleRu
    }
}


public struct DialectWordComparison: Identifiable, Equatable, Sendable {
    public let id: String
    public let wordRu: String
    public let meaningZh: String
    public let standardReadZh: String
    public let regionalReadZh: String
    public let regionTagZh: String

    public init(id: String, wordRu: String, meaningZh: String, standardReadZh: String, regionalReadZh: String, regionTagZh: String) {
        self.id = id
        self.wordRu = wordRu
        self.meaningZh = meaningZh
        self.standardReadZh = standardReadZh
        self.regionalReadZh = regionalReadZh
        self.regionTagZh = regionTagZh
    }
}

public enum RussianToolsEngine {
    public static let voicedVoicelessPairs: [(voiced: String, voiceless: String, exampleRu: String, exampleZh: String)] = [
        ("б", "п", "бар / пар", "酒吧 / 蒸汽"),
        ("в", "ф", "вот / фот(о)", "这里 / 照片"),
        ("г", "к", "год / кот", "年 / 猫"),
        ("д", "т", "дом / том", "房子 / 卷册"),
        ("ж", "ш", "жар / шар", "热 / 球"),
        ("з", "с", "зал / сал(ат)", "大厅 / 沙拉")
    ]

    public static let dialectNotes: [DialectNote] = [
        DialectNote(
            id: "central",
            regionZh: "中部 / 莫斯科标准语基础",
            regionRu: "Среднерусские (московская норма)",
            featureZh: "弱化读音（Аканье）：非重读 о 弱化读作近似 а",
            featureRu: "Аканье: безударное «о» звучит близко к «а»",
            sampleWord: "молоко\u{0301}",
            standardNoteZh: "标准语读作 [məɫɐˈko]",
            dialectNoteZh: "现代标准俄语正音规范即以莫斯科弱化音为核心。"
        ),
        DialectNote(
            id: "north",
            regionZh: "北部方言区（沃洛格达、阿尔汉格尔斯克等）",
            regionRu: "Севернорусское наречие",
            featureZh: "保留 о 音（Оканье）：非重读音节仍清晰读出 о",
            featureRu: "Оканье: чёткое «о» в безударных слогах",
            sampleWord: "молоко\u{0301}",
            standardNoteZh: "标准语读作 [məɫɐˈko]",
            dialectNoteZh: "北部传统方言中非重读 о 仍近似 [moloˈko]，辅音 г 为塞音 [g]。"
        ),
        DialectNote(
            id: "south",
            regionZh: "南部方言区（库尔斯克、沃罗涅日等）",
            regionRu: "Южнорусское наречие",
            featureZh: "擦音 г（Фрикативное г [ɣ]）与 яканье",
            featureRu: "Фрикативное [ɣ] на месте «г» и яканье",
            sampleWord: "го\u{0301}род / весна\u{0301}",
            standardNoteZh: "标准语 г 为浊软腭塞音 [ɡ]",
            dialectNoteZh: "南部方言中 г 常发成近似擦音 [ɣ]，非重读 е/я 倾向读作近似 я。"
        )
    ]

    private static let palladiusTable: [(String, String)] = [
        ("zhuang", "чжуан"), ("chuang", "чуан"), ("shuang", "шуан"),
        ("zhang", "чжан"), ("chang", "чан"), ("shang", "шан"), ("zheng", "чжэн"),
        ("cheng", "чэн"), ("sheng", "шэн"), ("zhong", "чжун"), ("chong", "чун"),
        ("xiang", "сян"), ("jiang", "цзян"), ("qiang", "цян"), ("liang", "лян"),
        ("niang", "нян"), ("xiong", "сюн"), ("jiong", "цзюн"), ("qiong", "цюн"),
        ("zhao", "чжао"), ("chao", "чао"), ("shao", "шао"), ("zhou", "чжоу"),
        ("chou", "чоу"), ("shou", "шоу"), ("zhai", "чжай"), ("chai", "чай"),
        ("shai", "шай"), ("zhan", "чжань"), ("chan", "чань"), ("shan", "шань"),
        ("zhen", "чжэнь"), ("chen", "чэнь"), ("shen", "шэнь"), ("wang", "ван"),
        ("yang", "ян"), ("ming", "мин"), ("ling", "лин"), ("jing", "цзин"),
        ("qing", "цин"), ("xing", "син"), ("feng", "фэн"), ("peng", "пэн"),
        ("meng", "мэн"), ("deng", "дэн"), ("teng", "тэн"), ("neng", "нэн"),
        ("leng", "лэн"), ("geng", "гэн"), ("keng", "кэн"), ("heng", "хэн"),
        ("dong", "дун"), ("tong", "тун"), ("long", "лун"), ("gong", "гун"),
        ("kong", "кун"), ("hong", "хун"), ("song", "сун"), ("zong", "цзун"),
        ("fang", "фан"), ("bang", "бан"), ("pang", "пан"), ("mang", "ман"),
        ("dang", "дан"), ("tang", "тан"), ("nang", "нан"), ("lang", "лан"),
        ("gang", "ган"), ("kang", "кан"), ("hang", "хан"), ("sang", "сан"),
        ("zang", "цзан"), ("cang", "цан"), ("xiao", "сяо"), ("jiao", "цзяо"),
        ("qiao", "цяо"), ("zhao", "чжао"), ("zhou", "чжоу"), ("yuan", "юань"),
        ("juan", "цзюань"), ("quan", "цюань"), ("xuan", "сюань"),
        ("li", "ли"), ("lu", "лу"), ("lv", "люй"), ("ma", "ма"), ("me", "мэ"),
        ("mi", "ми"), ("mo", "мо"), ("mu", "му"), ("ba", "ба"), ("bo", "бо"),
        ("bi", "би"), ("bu", "бу"), ("pa", "па"), ("po", "по"), ("pi", "пи"),
        ("pu", "пу"), ("fa", "фа"), ("fo", "фо"), ("fu", "фу"), ("da", "да"),
        ("de", "дэ"), ("di", "ди"), ("du", "ду"), ("ta", "та"), ("te", "тэ"),
        ("ti", "ти"), ("tu", "ту"), ("na", "на"), ("ne", "нэ"), ("ni", "ни"),
        ("nu", "ну"), ("la", "ла"), ("le", "лэ"), ("lo", "ло"), ("ga", "га"),
        ("ge", "гэ"), ("gu", "гу"), ("ka", "ка"), ("ke", "кэ"), ("ku", "ку"),
        ("ha", "ха"), ("he", "хэ"), ("hu", "ху"), ("ji", "цзи"), ("qi", "ци"),
        ("xi", "си"), ("zi", "цзы"), ("ci", "цы"), ("si", "сы"), ("wu", "у"),
        ("yu", "юй"), ("yi", "и"), ("ye", "е"), ("ya", "я"), ("ao", "ао"),
        ("an", "ань"), ("en", "энь"), ("ai", "ай"), ("ei", "эй"), ("ou", "оу"),
        ("wei", "вэй"), ("wen", "вэнь"), ("lin", "линь"), ("xin", "синь"),
        ("jin", "цзинь"), ("qin", "цинь"), ("min", "минь"), ("bin", "бинь"),
        ("pin", "пинь"), ("hua", "хуа"), ("jia", "цзя"), ("mei", "мэй"),
        ("lei", "лэй"), ("fei", "фэй"), ("bei", "бэй"), ("pei", "пэй"),
        ("han", "хань"), ("lan", "лань"), ("nan", "нань"), ("man", "мань"),
        ("pan", "пань"), ("ban", "бань"), ("dan", "дань"), ("tan", "тань"),
        ("fan", "фань"), ("gan", "гань"), ("kan", "кань"), ("san", "сань"),
        ("yan", "янь"), ("ran", "жань"), ("wan", "вань"), ("sun", "сунь"),
        ("jun", "цзюнь"), ("kun", "кунь"), ("lun", "лунь"), ("guo", "го"),
        ("luo", "ло"), ("duo", "до"), ("tuo", "то"), ("nuo", "но"), ("huo", "хо"),
        ("zhu", "чжу"), ("chu", "чу"), ("shu", "шу"), ("zhi", "чжи"),
        ("chi", "чи"), ("shi", "ши"), ("ri", "жи"), ("he", "хэ"), ("xu", "сюй"),
        ("ju", "цзюй"), ("qu", "цюй"), ("su", "су"), ("zu", "цзу"), ("cu", "цу"),
        ("bo", "бо"), ("er", "эр"), ("a", "а"), ("e", "э"), ("o", "о")
    ]

    /// 帕拉季（Палладий）拼音转俄文姓名音译（按空格分隔音节，如 "Li Ming" -> "Ли Мин"）
    public static func transliteratePinyinName(_ pinyin: String) -> String {
        let parts = pinyin
            .lowercased()
            .components(separatedBy: CharacterSet.whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        guard !parts.isEmpty else { return "" }

        let mapped = parts.map { part -> String in
            let cyr = transliterateSingleSyllableStream(part)
            guard let first = cyr.first else { return "" }
            return String(first).uppercased(with: Locale(identifier: "ru_RU")) + cyr.dropFirst()
        }
        return mapped.joined(separator: " ")
    }

    private static func transliterateSingleSyllableStream(_ input: String) -> String {
        var remaining = input
        var out = ""
        while !remaining.isEmpty {
            if let match = palladiusTable.first(where: { remaining.hasPrefix($0.0) }) {
                out += match.1
                remaining.removeFirst(match.0.count)
            } else {
                let ch = remaining.removeFirst()
                out.append(ch)
            }
        }
        return out
    }

    private static let russianVowels: Set<Character> = ["а", "е", "ё", "и", "о", "у", "ы", "э", "ю", "я"]

    /// 按俄语元音切分教学音节
    public static func splitSyllables(_ word: String) -> [String] {
        let clean = RussianTextProcessor.normalizeRussianWord(word)
        guard !clean.isEmpty else { return [] }
        let chars = Array(clean)
        let vowelIndices = chars.indices.filter { russianVowels.contains(chars[$0]) }
        guard vowelIndices.count > 1 else { return [clean] }

        var syllables: [String] = []
        var start = 0
        for vPos in 0..<(vowelIndices.count - 1) {
            let v1 = vowelIndices[vPos]
            let v2 = vowelIndices[vPos + 1]
            let consonantsBetween = v2 - v1 - 1
            let cut: Int
            if consonantsBetween <= 1 {
                cut = v1 + 1
            } else {
                cut = v1 + 2
            }
            syllables.append(String(chars[start..<cut]))
            start = cut
        }
        syllables.append(String(chars[start..<chars.count]))
        return syllables
    }

    /// 生成教学用近似 IPA 音标（支持 U+0301 重音与非重读 о 弱化提示）
    public static func roughIPA(_ word: String) -> String {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let hasExplicitStress = trimmed.unicodeScalars.contains("\u{0301}") || trimmed.lowercased().contains("ё")
        let lower = trimmed.lowercased(with: Locale(identifier: "ru_RU"))
        var result = ""
        let chars = Array(lower)
        for ch in chars {
            let isStressed = ch.unicodeScalars.contains("\u{0301}") || ch == "ё"
            let base = RussianTextProcessor.stripAcuteAccents(from: String(ch))
            if isStressed { result += "ˈ" }
            switch base {
            case "а": result += "a"
            case "б": result += "b"
            case "в": result += "v"
            case "г": result += "ɡ"
            case "д": result += "d"
            case "е": result += isStressed ? "je" : "ɪ"
            case "ё": result += "jo"
            case "ж": result += "ʐ"
            case "з": result += "z"
            case "и": result += "i"
            case "й": result += "j"
            case "к": result += "k"
            case "л": result += "ɫ"
            case "м": result += "m"
            case "н": result += "n"
            case "о": result += (isStressed || !hasExplicitStress) ? "o" : "ɐ"
            case "п": result += "p"
            case "р": result += "r"
            case "с": result += "s"
            case "т": result += "t"
            case "у": result += "u"
            case "ф": result += "f"
            case "х": result += "x"
            case "ц": result += "t͡s"
            case "ч": result += "t͡ɕ"
            case "ш": result += "ʂ"
            case "щ": result += "ɕː"
            case "ъ": result += ""
            case "ы": result += "ɨ"
            case "ь": result += "ʲ"
            case "э": result += "ɛ"
            case "ю": result += "ju"
            case "я": result += isStressed ? "ja" : "ɪ"
            default: result += base
            }
        }
        return "[\(result)]"
    }

    public static func evaluateTyping(target: String, typed: String) -> TypingEvaluation {
        let normTarget = Array(RussianTextProcessor.stripAcuteAccents(from: target).lowercased().trimmingCharacters(in: .whitespacesAndNewlines))
        let normTyped = Array(RussianTextProcessor.stripAcuteAccents(from: typed).lowercased().trimmingCharacters(in: .whitespacesAndNewlines))
        guard !normTarget.isEmpty else {
            return TypingEvaluation(matchedPrefixCount: 0, totalTargetCount: 0, accuracyPercent: 100, isComplete: true)
        }
        var prefix = 0
        for i in 0..<min(normTarget.count, normTyped.count) {
            if normTarget[i] == normTyped[i] {
                prefix += 1
            } else {
                break
            }
        }
        let matchingPositions = (0..<min(normTarget.count, normTyped.count)).filter { normTarget[$0] == normTyped[$0] }.count
        let denom = max(normTyped.count, 1)
        let acc = normTyped.isEmpty ? 100 : Int((Double(matchingPositions) / Double(denom) * 100).rounded())
        let complete = normTyped == normTarget
        return TypingEvaluation(
            matchedPrefixCount: prefix,
            totalTargetCount: normTarget.count,
            accuracyPercent: acc,
            isComplete: complete
        )
    }

    public static let cursiveConfusions: [CursiveConfusionPair] = [
        CursiveConfusionPair(id: "cc-t", printLetter: "Т т", cursiveLookalike: "像拉丁字母 m", noteZh: "俄语手写体小写 т 形似三竖的 m，与拉丁字母 t 完全不同。", noteRu: "Строчная рукописная «т» похожа на латинскую «m»."),
        CursiveConfusionPair(id: "cc-p", printLetter: "П п", cursiveLookalike: "像拉丁字母 n", noteZh: "俄语手写体小写 п 形似两竖的 n，注意与 и 区分顶部弯钩方向。", noteRu: "Строчная «п» в прописи похожа на «n»."),
        CursiveConfusionPair(id: "cc-i", printLetter: "И и", cursiveLookalike: "像拉丁字母 u", noteZh: "手写体小写 и 底部连接形似 u，与 ш 连写时需仔细数清竖画。", noteRu: "Строчная «и» напоминает «u»; в связках с «ш/л» важно считать элементы."),
        CursiveConfusionPair(id: "cc-g", printLetter: "Г г", cursiveLookalike: "像倒圆弧 r", noteZh: "手写体小写 г 是一道圆润的弧线，初看容易误认成小波浪。", noteRu: "Строчная «г» пишется как плавная дуга."),
        CursiveConfusionPair(id: "cc-d", printLetter: "Д д", cursiveLookalike: "像拉丁字母 g", noteZh: "手写体小写 д 带向下回环，与拉丁手写体 g 十分接近。", noteRu: "Строчная «д» часто пишется с нижней петлёй, как «g»."),
        CursiveConfusionPair(id: "cc-sh", printLetter: "Ш ш / Щ щ", cursiveLookalike: "三连竖钩", noteZh: "ш 与 щ 在手写体里仅靠右下角小尾巴区分，连写 шиншилла 尤为考验辨认。", noteRu: "«ш» и «щ» различаются только нижней петелькой справа.")
    ]

    public static let commonChineseSurnames: [SurnameTransliteration] = [
        SurnameTransliteration(id: "sn-wang", hanzi: "王", pinyin: "Wang", russian: "Ван"),
        SurnameTransliteration(id: "sn-li", hanzi: "李", pinyin: "Li", russian: "Ли"),
        SurnameTransliteration(id: "sn-zhang", hanzi: "张", pinyin: "Zhang", russian: "Чжан"),
        SurnameTransliteration(id: "sn-liu", hanzi: "刘", pinyin: "Liu", russian: "Лю"),
        SurnameTransliteration(id: "sn-chen", hanzi: "陈", pinyin: "Chen", russian: "Чэнь"),
        SurnameTransliteration(id: "sn-yang", hanzi: "杨", pinyin: "Yang", russian: "Ян"),
        SurnameTransliteration(id: "sn-huang", hanzi: "黄", pinyin: "Huang", russian: "Хуан"),
        SurnameTransliteration(id: "sn-zhao", hanzi: "赵", pinyin: "Zhao", russian: "Чжао"),
        SurnameTransliteration(id: "sn-wu", hanzi: "吴", pinyin: "Wu", russian: "У"),
        SurnameTransliteration(id: "sn-zhou", hanzi: "周", pinyin: "Zhou", russian: "Чжоу"),
        SurnameTransliteration(id: "sn-xu", hanzi: "徐", pinyin: "Xu", russian: "Сюй"),
        SurnameTransliteration(id: "sn-sun", hanzi: "孙", pinyin: "Sun", russian: "Сунь"),
        SurnameTransliteration(id: "sn-ma", hanzi: "马", pinyin: "Ma", russian: "Ма"),
        SurnameTransliteration(id: "sn-zhu", hanzi: "朱", pinyin: "Zhu", russian: "Чжу"),
        SurnameTransliteration(id: "sn-hu", hanzi: "胡", pinyin: "Hu", russian: "Ху"),
        SurnameTransliteration(id: "sn-lin", hanzi: "林", pinyin: "Lin", russian: "Линь")
    ]

    public static let phoneticReductionExamples: [PhoneticRuleExample] = [
        PhoneticRuleExample(id: "pr-akanie", word: "молоко\u{0301}", ipa: "[məɫɐˈko]", ruleZh: "非重读 о 弱化（аканье）：重音前第一音节读作近似 [ɐ]，更早音节弱化为 [ə]。", ruleRu: "Аканье: безударные «о» ослабляются до [ɐ] и [ə]."),
        PhoneticRuleExample(id: "pr-ikanie", word: "весна\u{0301}", ipa: "[vʲɪˈsna]", ruleZh: "非重读 е/я 弱化（иканье）：重音前的 е 倾向读作短而轻的 [ɪ]。", ruleRu: "Иканье: безударная «е» перед ударением звучит близко к [ɪ]."),
        PhoneticRuleExample(id: "pr-devoice", word: "го\u{0301}род", ipa: "[ˈɡorət]", ruleZh: "词尾浊辅音清化：词尾的 д 读作对应的清辅音 [t]（类似 б→п, в→ф, г→к）。", ruleRu: "Оглушение на конце слова: конечная «д» звучит как [t]."),
        PhoneticRuleExample(id: "pr-voice", word: "вокза\u{0301}л", ipa: "[vɐɡˈzaɫ]", ruleZh: "逆向同化浊化：清辅音 к 在浊辅音 з 前同化为浊辅音 [ɡ]。", ruleRu: "Озвончение: «к» перед звонкой «з» произносится как [ɡ]."),
        PhoneticRuleExample(id: "pr-silent", word: "здра\u{0301}вствуйте", ipa: "[ˈzdrastvʊjtʲɪ]", ruleZh: "辅音群简化：вств 中的第一个 в 在自然语流中不发音。", ruleRu: "Непроизносимый согласный: первая «в» в «вств» опускается.")
    ]

    public static let dialectWordComparisons: [DialectWordComparison] = [
        DialectWordComparison(id: "dw-1", wordRu: "молоко\u{0301}", meaningZh: "牛奶", standardReadZh: "标准语弱化读作 [məɫɐˈko]", regionalReadZh: "北部方言保留非重读 о，近似 [moloˈko]", regionTagZh: "北部 оканье"),
        DialectWordComparison(id: "dw-2", wordRu: "го\u{0301}род", meaningZh: "城市", standardReadZh: "标准语首音为塞音 [ɡ]，尾音清化 [t]", regionalReadZh: "南部方言首音 г 读作浊擦音 [ɣ]", regionTagZh: "南部擦音 г"),
        DialectWordComparison(id: "dw-3", wordRu: "весна\u{0301}", meaningZh: "春天", standardReadZh: "标准语非重读 е 读作近似 [ɪ]", regionalReadZh: "南部方言倾向 яканье，近似 [vʲaˈsna]", regionTagZh: "南部 яканье"),
        DialectWordComparison(id: "dw-4", wordRu: "хорошо\u{0301}", meaningZh: "好；不错", standardReadZh: "标准语前两个 о 弱化为 [ə/ɐ]", regionalReadZh: "北部方言三个 о 均读作较清晰的 [o]", regionTagZh: "北部 оканье"),
        DialectWordComparison(id: "dw-5", wordRu: "вода\u{0301}", meaningZh: "水", standardReadZh: "标准语读作 [vɐˈda]", regionalReadZh: "北部传统方言保留圆唇 [voˈda]", regionTagZh: "北部 оканье"),
        DialectWordComparison(id: "dw-6", wordRu: "снег", meaningZh: "雪", standardReadZh: "标准语词尾 г 清化为塞音 [k]", regionalReadZh: "南部擦音区词尾易清化为擦音 [x]", regionTagZh: "南部擦音 г"),
        DialectWordComparison(id: "dw-7", wordRu: "село\u{0301}", meaningZh: "村庄", standardReadZh: "标准语首音节 е 弱化为 [ɪ]", regionalReadZh: "南部方言中首音节更接近 [ʲa]", regionTagZh: "南部 яканье"),
        DialectWordComparison(id: "dw-8", wordRu: "говори\u{0301}ть", meaningZh: "说话", standardReadZh: "标准语前两个 о 弱化，г 为塞音 [ɡ]", regionalReadZh: "北部保留 о 音，南部 г 带擦音色彩", regionTagZh: "南北综合对照"),
        DialectWordComparison(id: "dw-9", wordRu: "снег", meaningZh: "雪", standardReadZh: "标准语词尾清化读作 [сн’эк]，元音清晰收口", regionalReadZh: "北方方言词尾清化偏轻；南方部分地区词尾带柔和摩擦音 [х]", regionTagZh: "北方方言 vs 南方方言"),
        DialectWordComparison(id: "dw-10", wordRu: "хорошо\u{0301}", meaningZh: "好、不错", standardReadZh: "标准语弱化为 [хърашо\u{0301}]，重音前第一音节读短 [а]", regionalReadZh: "伏尔加北部保留清晰 [о]（оканье）；乌拉尔口语语速偏快且词尾略收短", regionTagZh: "伏尔加北部 vs 乌拉尔"),
        DialectWordComparison(id: "dw-11", wordRu: "понеде\u{0301}льник", meaningZh: "星期一", standardReadZh: "标准语重音在 -де-，词首 по- 弱化为 [па]", regionalReadZh: "科斯特罗马一带词首 о 读得圆润；莫斯科口语中第一音节弱化明显", regionTagZh: "科斯特罗马 vs 莫斯科"),
        DialectWordComparison(id: "dw-12", wordRu: "я\u{0301}блоко", meaningZh: "苹果", standardReadZh: "标准语词末 -ко 弱化近 [ка]，重音在首音节", regionalReadZh: "沃洛格达口语词末仍保留轻微 [о] 音色；南部口语词末元音更偏向开放 [а]", regionTagZh: "沃洛格达 vs 南部方言"),
        DialectWordComparison(id: "dw-13", wordRu: "доро\u{0301}га", meaningZh: "道路", standardReadZh: "标准语读 [даро\u{0301}га]，г 为清晰的爆破浊辅音", regionalReadZh: "北方多读清晰 [доро\u{0301}га]；顿河沿岸口语中 г 常带柔和擦音 [ɣ]", regionTagZh: "北方方言 vs 顿河沿岸"),
        DialectWordComparison(id: "dw-14", wordRu: "ве\u{0301}чер", meaningZh: "傍晚", standardReadZh: "标准语读 [в’э\u{0301}ч’ир]，非重音 е 偏短 [и]", regionalReadZh: "圣彼得堡语调平稳且词尾 р 清晰；乌拉尔部分口语中重音后元音更短促", regionTagZh: "圣彼得堡 vs 乌拉尔")
    ]

    public struct PhonicsPairQuestion: Identifiable, Equatable, Sendable {
        public let id: String
        public let left: String
        public let right: String
        public let correctIsLeft: Bool
        public let noteZh: String

        public var target: String { correctIsLeft ? left : right }

        public init(id: String, left: String, right: String, correctIsLeft: Bool, noteZh: String) {
            self.id = id
            self.left = left
            self.right = right
            self.correctIsLeft = correctIsLeft
            self.noteZh = noteZh
        }
    }

    public static let phonicsListeningPairs: [PhonicsPairQuestion] = [
        PhonicsPairQuestion(id: "ph-bapa", left: "ба", right: "па", correctIsLeft: true, noteZh: "清浊对比：б 声带振动，п 清送气感更弱。"),
        PhonicsPairQuestion(id: "ph-paba", left: "ба", right: "па", correctIsLeft: false, noteZh: "清浊对比：注意 п 开头不振动声带。"),
        PhonicsPairQuestion(id: "ph-zhasha", left: "жа", right: "ша", correctIsLeft: true, noteZh: "清浊卷舌对比：ж 浊音，ш 清音。"),
        PhonicsPairQuestion(id: "ph-shazha", left: "жа", right: "ша", correctIsLeft: false, noteZh: "清浊卷舌对比：ш 气流明显且不振声带。"),
        PhonicsPairQuestion(id: "ph-zasa", left: "за", right: "са", correctIsLeft: true, noteZh: "清浊齿音对比：з 浊音，с 清音。"),
        PhonicsPairQuestion(id: "ph-saza", left: "за", right: "са", correctIsLeft: false, noteZh: "清浊齿音对比：с 为纯清擦音。"),
        PhonicsPairQuestion(id: "ph-mamya", left: "ма", right: "мя", correctIsLeft: true, noteZh: "硬软辅音对比：ма 硬音，мя 舌面前部抬高软化。"),
        PhonicsPairQuestion(id: "ph-myama", left: "ма", right: "мя", correctIsLeft: false, noteZh: "硬软辅音对比：мя 带明显腭化过渡音。")
    ]

    public static let typingShortSentences: [(ru: String, zh: String)] = [
        ("Сегодня тёплое утро.", "今天早晨很暖和。"),
        ("Я читаю новую книгу.", "我在读一本新书。"),
        ("Мы идём в библиотеку.", "我们正去图书馆。"),
        ("В комнате тихо и светло.", "房间里安静又明亮。"),
        ("Спасибо за быстрый ответ.", "感谢你的快速回复。")
    ]

    public static let bestTypingCPMKey = "pangyi.tools.typing.bestCPM.v1"

    public static func computeCharactersPerMinute(charCount: Int, elapsedSeconds: Double) -> Int {
        guard charCount > 0, elapsedSeconds > 0.2 else { return 0 }
        return Int((Double(charCount) / elapsedSeconds * 60.0).rounded())
    }

    public static func loadBestTypingCPM(defaults: UserDefaults = .standard) -> Int {
        if let num = defaults.object(forKey: bestTypingCPMKey) as? NSNumber {
            return max(0, num.intValue)
        }
        return 0
    }

    @discardableResult
    public static func updateBestTypingCPM(_ cpm: Int, defaults: UserDefaults = .standard) -> Int {
        let current = loadBestTypingCPM(defaults: defaults)
        let best = max(current, cpm)
        defaults.set(best, forKey: bestTypingCPMKey)
        return best
    }

}


public struct NameTransliterationExample: Identifiable, Equatable, Sendable {
    public let id: String
    public let chinese: String
    public let russian: String
    public let noteZh: String

    public init(id: String, chinese: String, russian: String, noteZh: String) {
        self.id = id
        self.chinese = chinese
        self.russian = russian
        self.noteZh = noteZh
    }
}

public extension RussianToolsEngine {
    /// 8 个原创双字名与复姓俄语帕拉季音译示例
    static let compoundAndGivenNameExamples: [NameTransliterationExample] = [
        NameTransliterationExample(id: "name-ouyang", chinese: "欧阳", russian: "Оуян", noteZh: "复姓连写：ou 译作 оу，yang 译作 ян，重音常落在第二音节。"),
        NameTransliterationExample(id: "name-sima", chinese: "司马", russian: "Сыма", noteZh: "复姓连写：si 对应 сы，注意与西（си）区分。"),
        NameTransliterationExample(id: "name-shangguan", chinese: "上官", russian: "Шангуань", noteZh: "复姓连写：shang 译作 шан，guan 末尾 -n 用软音符号 ь 标记。"),
        NameTransliterationExample(id: "name-zhuge", chinese: "诸葛", russian: "Чжугэ", noteZh: "复姓连写：zhu 译作 чжу，ge 译作 гэ，避免写成 ге。"),
        NameTransliterationExample(id: "name-mingyuan", chinese: "明远", russian: "Минъюань", noteZh: "双字名连写：前字尾音 -n 接后字元音 ю 时加硬音符号 ъ 隔音。"),
        NameTransliterationExample(id: "name-zhixing", chinese: "知行", russian: "Чжисин", noteZh: "双字名连写：zhi 按传统音译作 чжи，xing 译作 син。"),
        NameTransliterationExample(id: "name-anning", chinese: "安宁", russian: "Аньнин", noteZh: "双字名连写：an 末尾加 ь 构成 ань，后接 ning 译作 нин。"),
        NameTransliterationExample(id: "name-qinghe", chinese: "青禾", russian: "Цинхэ", noteZh: "双字名连写：qing 译作 цин，he 译作 хэ，读音干脆不卷舌。")
    ]
}

// MARK: - Device-Only Typing Recent 10 CPM Persistence

public struct TypingSpeedRecord: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let cpm: Int
    public let recordedAt: Date

    public init(id: String = UUID().uuidString, cpm: Int, recordedAt: Date = Date()) {
        self.id = id
        self.cpm = cpm
        self.recordedAt = recordedAt
    }
}

public enum TypingRecentSpeedsStore {
    public static let storageKey = "pangyi.tools.typing.recent10.v1"
    public static let maxCount = 10

    public static func load(defaults: UserDefaults = .standard) -> [TypingSpeedRecord] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([TypingSpeedRecord].self, from: data) else {
            return []
        }
        return decoded
    }

    @discardableResult
    public static func record(cpm: Int, at date: Date = Date(), defaults: UserDefaults = .standard) -> [TypingSpeedRecord] {
        let clamped = max(0, cpm)
        var list = load(defaults: defaults)
        list.insert(TypingSpeedRecord(cpm: clamped, recordedAt: date), at: 0)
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

// MARK: - Device-Only Handwriting Draft (<= 200 chars)

public enum HandwritingDraftStore {
    public static let storageKey = "pangyi.tools.handwriting.lastText.v1"
    public static let maxLength = 200

    public static func load(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func save(_ text: String, defaults: UserDefaults = .standard) {
        let limited = String(text.prefix(maxLength))
        defaults.set(limited, forKey: storageKey)
    }
}

// MARK: - Device-Only Name Transliteration Recent 8 History

public enum NameTransliterationHistoryStore {
    public static let storageKey = "pangyi.tools.nameTranslit.recent8.v1"
    public static let maxCount = 8

    public static func load(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    @discardableResult
    public static func record(_ name: String, defaults: UserDefaults = .standard) -> [String] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return load(defaults: defaults) }
        var list = load(defaults: defaults)
        list.removeAll { $0 == trimmed }
        list.insert(trimmed, at: 0)
        if list.count > maxCount {
            list = Array(list.prefix(maxCount))
        }
        defaults.set(list, forKey: storageKey)
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

// MARK: - Device-Only Writing & Phonics Last Letter Persistence

public enum WritingPhonicsProgressStore {
    public static let storageKey = "pangyi.tools.writing.lastLetterID.v1"

    public static func loadLastLetterID(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func saveLastLetterID(_ id: String, defaults: UserDefaults = .standard) {
        defaults.set(id, forKey: storageKey)
    }
}

// MARK: - Soft Sign (ь) vs Hard Sign (ъ) Listening/Distinction Quiz (6 MCQs from existing alphabet examples)

public struct SoftSignQuizQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let maskedWord: String
    public let fullWord: String
    public let meaningZh: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        maskedWord: String,
        fullWord: String,
        meaningZh: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.maskedWord = maskedWord
        self.fullWord = fullWord
        self.meaningZh = meaningZh
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public enum SoftSignQuizBuilder {
    public static func buildQuestions(from letters: [RussianLetter] = [], limit: Int = 6) -> [SoftSignQuizQuestion] {
        var pool: [(word: String, meaningZh: String, isSoft: Bool, note: String)] = []
        var seen: Set<String> = []

        for letter in letters {
            for example in letter.examples {
                let ex = example.stressedWord.isEmpty ? example.word : example.stressedWord
                let lower = ex.lowercased()
                if lower.contains("ь") && !lower.contains("ъ") && seen.insert(lower).inserted {
                    pool.append((ex, example.meaningZh, true, "「\(ex)」中的软音符号 ь 使前面辅音软化（例词来自字母表）。"))
                } else if lower.contains("ъ") && !lower.contains("ь") && seen.insert(lower).inserted {
                    pool.append((ex, example.meaningZh, false, "「\(ex)」中的硬音符号 ъ 起到隔音作用，前辅音保持硬音（例词来自字母表）。"))
                }
            }
        }

        // Supplement with already-included alphabet/course example words if letters array is partial
        let fallbacks: [(word: String, meaningZh: String, isSoft: Bool, note: String)] = [
            ("тетра́дь", "笔记本", true, "「тетра́дь」词尾使用软音符号 ь，使 д 软化。"),
            ("объе́кт", "对象/项目", false, "「объе́кт」前缀 об- 接 е 时使用硬音符号 ъ 隔音。"),
            ("семья́", "家庭", true, "「семья́」词根内使用软音符号 ь 隔音并软化 м。"),
            ("подъе́зд", "楼道/单元门", false, "「подъе́зд」前缀 под- 接 е 时使用硬音符号 ъ 隔音。"),
            ("день", "白天/天", true, "「день」词尾使用软音符号 ь，使 н 软化。"),
            ("съесть", "吃掉", false, "「съесть」前缀 с- 接 е 时使用硬音符号 ъ 隔音。")
        ]
        for fb in fallbacks where pool.count < limit {
            let k = fb.word.lowercased()
            if seen.insert(k).inserted {
                pool.append(fb)
            }
        }

        let opts = ["ь（软音符号）", "ъ（硬音符号）"]
        return pool.prefix(limit).enumerated().map { idx, item in
            let masked = item.word
                .replacingOccurrences(of: "ь", with: "___")
                .replacingOccurrences(of: "ъ", with: "___")
            return SoftSignQuizQuestion(
                id: "soft-sign-\(idx + 1)-\(item.word)",
                maskedWord: masked,
                fullWord: item.word,
                meaningZh: item.meaningZh,
                options: opts,
                correctIndex: item.isSoft ? 0 : 1,
                explanationZh: item.note
            )
        }
    }
}

public enum SoftSignWrongStore {
    public static let storageKey = "pangyi.tools.softSignQuiz.wrongIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    @discardableResult
    public static func recordWrong(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        if !list.contains(questionID) {
            list.append(questionID)
            defaults.set(list, forKey: storageKey)
        }
        return list
    }

    @discardableResult
    public static func remove(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        list.removeAll { $0 == questionID }
        defaults.set(list, forKey: storageKey)
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public enum PhonicsLastSyllableStore {
    public static let storageKey = "pangyi.tools.phonics.lastSyllable.v1"

    public static func load(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func save(_ syllable: String, defaults: UserDefaults = .standard) {
        defaults.set(syllable, forKey: storageKey)
    }
}

public extension NameTransliterationHistoryStore {
    @discardableResult
    public static func remove(_ name: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        list.removeAll { $0 == name }
        defaults.set(list, forKey: storageKey)
        return list
    }
}
