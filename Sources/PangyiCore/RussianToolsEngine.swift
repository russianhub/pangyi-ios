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
}
