import Foundation

public enum BilingualReadingLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case a1 = "A1"
    case a2 = "A2"
    case b1 = "B1"
    case b2 = "B2"

    public var id: String { rawValue }

    public func title(ru: Bool) -> String {
        switch self {
        case .a1: return ru ? "A1 · Начальный" : "A1 · 入门"
        case .a2: return ru ? "A2 · Базовый" : "A2 · 基础"
        case .b1: return ru ? "B1 · Средний" : "B1 · 进阶"
        case .b2: return ru ? "B2 · Продвинутый" : "B2 · 冲刺"
        }
    }
}

public struct BilingualReadingSentence: Identifiable, Hashable, Sendable {
    public let id: String
    public let russian: String
    public let chinese: String
    public let noteZh: String?

    public init(id: String, russian: String, chinese: String, noteZh: String? = nil) {
        self.id = id
        self.russian = russian
        self.chinese = chinese
        self.noteZh = noteZh
    }
}

public struct BilingualReadingVocab: Identifiable, Hashable, Sendable {
    public let id: String
    public let lemma: String
    public let stressed: String
    public let posZh: String
    public let glossZh: String

    public init(id: String, lemma: String, stressed: String, posZh: String, glossZh: String) {
        self.id = id
        self.lemma = lemma
        self.stressed = stressed
        self.posZh = posZh
        self.glossZh = glossZh
    }
}

public struct BilingualReadingQuiz: Identifiable, Hashable, Sendable {
    public let id: String
    public let questionZh: String
    public let questionRu: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        questionZh: String,
        questionRu: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.questionZh = questionZh
        self.questionRu = questionRu
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public struct BilingualReadingArticle: Identifiable, Hashable, Sendable {
    public let id: String
    public let level: BilingualReadingLevel
    public let categoryZh: String
    public let categoryRu: String
    public let titleRu: String
    public let titleZh: String
    public let summaryZh: String
    public let estimatedMinutes: Int
    public let sentences: [BilingualReadingSentence]
    public let keyVocab: [BilingualReadingVocab]
    public let culturalTipZh: String
    public let quiz: BilingualReadingQuiz

    public var fullRussianText: String {
        sentences.map(\.russian).joined(separator: " ")
    }

    public func category(ru: Bool) -> String { ru ? categoryRu : categoryZh }
    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
}

/// 100% original, offline-ready graded Russian bilingual reading library (A1–B2)
/// built specifically for Pangyi's tap-to-read audio & stress-annotation reader.
public enum BilingualReadingLibrary {
    public static func articles(for level: BilingualReadingLevel? = nil) -> [BilingualReadingArticle] {
        guard let level else { return allArticles }
        return allArticles.filter { $0.level == level }
    }

    public static let allArticles: [BilingualReadingArticle] = [
        // MARK: - A1 入门
        BilingualReadingArticle(
            id: "br-a1-moscow-morning",
            level: .a1,
            categoryZh: "日常生活",
            categoryRu: "Повседневная жизнь",
            titleRu: "Утро в Москве",
            titleZh: "莫斯科的早晨",
            summaryZh: "从清晨起床、喝红茶到乘地铁去大学，掌握 A1 最常用的动词现在时与时间表达。",
            estimatedMinutes: 3,
            sentences: [
                .init(id: "s1", russian: "Меня зовут Анна, я живу в Москве.", chinese: "我叫安娜，我住在莫斯科。", noteZh: "жить в + 第六格（前置格）：в Москве"),
                .init(id: "s2", russian: "Каждое утро я встаю в семь часов.", chinese: "每天早上我七点起床。", noteZh: "в + 第四格表示具体时刻"),
                .init(id: "s3", russian: "Я открываю окно и смотрю на тихую улицу.", chinese: "我打开窗户，望着安静的街道。"),
                .init(id: "s4", russian: "На завтрак я обычно пью горячий чай и ем хлеб с сыром.", chinese: "早餐我通常喝热茶，吃奶酪面包。", noteZh: "с + 第五格（工具格）：с сыром"),
                .init(id: "s5", russian: "В восемь часов я иду на станцию метро и еду в университет.", chinese: "八点整我走到地铁站，乘车去大学。", noteZh: "идти（步行）vs ехать（乘交通工具）")
            ],
            keyVocab: [
                .init(id: "v1", lemma: "утро", stressed: "у\u{0301}тро", posZh: "名词·中", glossZh: "早晨"),
                .init(id: "v2", lemma: "завтрак", stressed: "за\u{0301}втрак", posZh: "名词·阳", glossZh: "早餐"),
                .init(id: "v3", lemma: "горячий", stressed: "горя\u{0301}чий", posZh: "形容词", glossZh: "热的，滚烫的"),
                .init(id: "v4", lemma: "улица", stressed: "у\u{0301}лица", posZh: "名词·阴", glossZh: "街道")
            ],
            culturalTipZh: "在俄罗斯，早餐（завтрак）常见红茶配奶酪三明治（бутерброд с сыром）或燕麦粥（каша）。注意俄语严格区分步行（идти）与乘车（ехать）。",
            quiz: .init(
                id: "q1",
                questionZh: "安娜每天早上几点去地铁站？",
                questionRu: "Во сколько Анна идёт к метро?",
                options: ["七点（в семь часов）", "八点（в восемь часов）", "九点（в девять часов）"],
                correctIndex: 1,
                explanationZh: "原文第五句明确说：В восемь часов я иду на станцию метро（八点整我走到地铁站）。"
            )
        ),
        BilingualReadingArticle(
            id: "br-a1-russian-tea",
            level: .a1,
            categoryZh: "饮食文化",
            categoryRu: "Кулинария",
            titleRu: "Русский чай и десерты",
            titleZh: "俄罗斯红茶与甜点",
            summaryZh: "了解俄罗斯人待客必备的茶桌文化：红茶、柠檬、果酱与经典蜂蜜蛋糕。",
            estimatedMinutes: 3,
            sentences: [
                .init(id: "s1", russian: "В России люди очень любят пить чёрный чай.", chinese: "在俄罗斯，人们非常喜欢喝红茶。", noteZh: "俄语中“红茶”直译为 чёрный чай（黑茶）"),
                .init(id: "s2", russian: "Часто в чашку добавляют дольку свежего лимона или мёд.", chinese: "人们常常在杯子里加一片新鲜柠檬或蜂蜜。"),
                .init(id: "s3", russian: "Когда приходят гости, хозяйка сразу ставит на стол сладости.", chinese: "当客人来访时，女主人会立刻把甜点摆上桌。"),
                .init(id: "s4", russian: "На столе стоят варенье, пряники и знаменитый торт медовик.", chinese: "桌上摆着果酱、姜饼和著名的蜂蜜蛋糕。"),
                .init(id: "s5", russian: "За чаем друзья долго разговаривают и рассказывают новости.", chinese: "喝茶时，朋友们会聊上很久，分享近况。", noteZh: "за чаем 表示“喝茶期间”")
            ],
            keyVocab: [
                .init(id: "v1", lemma: "варенье", stressed: "варе\u{0301}нье", posZh: "名词·中", glossZh: "果酱（整颗果肉熬制）"),
                .init(id: "v2", lemma: "гость", stressed: "гость", posZh: "名词·阳", glossZh: "客人"),
                .init(id: "v3", lemma: "сладости", stressed: "сла\u{0301}дости", posZh: "名词·复", glossZh: "甜食，点心"),
                .init(id: "v4", lemma: "знаменитый", stressed: "знамени\u{0301}тый", posZh: "形容词", glossZh: "著名的")
            ],
            culturalTipZh: "中文里的“红茶”在俄语中叫 чёрный чай（按茶叶干茶色泽命名）；而俄式果酱（варенье）通常保留完整果粒，常配茶直接舀着吃。",
            quiz: .init(
                id: "q2",
                questionZh: "俄语中表达“红茶”应该怎么说？",
                questionRu: "Как по-русски называется привычный нам красный чай?",
                options: ["красный чай", "чёрный чай", "белый чай"],
                correctIndex: 1,
                explanationZh: "俄语与英语一样按干茶颜色称为 чёрный чай。"
            )
        ),

        // MARK: - A2 基础
        BilingualReadingArticle(
            id: "br-a2-moscow-metro",
            level: .a2,
            categoryZh: "城市建筑",
            categoryRu: "Город и архитектура",
            titleRu: "Московское метро: подземные дворцы",
            titleZh: "莫斯科地铁：地下宫殿",
            summaryZh: "走进被誉为“地下艺术宫殿”的莫斯科地铁，学习交通出行与建筑描写的实用句型。",
            estimatedMinutes: 4,
            sentences: [
                .init(id: "s1", russian: "Московское метро — один из самых красивых и быстрых видов транспорта в мире.", chinese: "莫斯科地铁是世界上最美丽、最高效的交通方式之一。", noteZh: "один из + 复数第二格：самых красивых видов"),
                .init(id: "s2", russian: "Первая линия открылась в мае 1935 года и сразу удивила горожан.", chinese: "第一条线路于 1935 年 5 月开通，立刻让市民惊叹不已。"),
                .init(id: "s3", russian: "Многие старые станции украшены мрамором, мозаикой и высокими люстрами.", chinese: "许多老车站装饰着大理石、马赛克壁画和高大的吊灯。", noteZh: "украшены + 第五格（被……装饰）"),
                .init(id: "s4", russian: "В час пик поезда приходят почти каждую минуту, поэтому пассажиры редко ждут долго.", chinese: "高峰期列车几乎每分钟就来一趟，因此乘客很少久等。"),
                .init(id: "s5", russian: "Туристы часто покупают один билет и устраивают экскурсию прямо под землёй.", chinese: "游客经常买一张票，直接在地下来一场建筑观光之旅。")
            ],
            keyVocab: [
                .init(id: "v1", lemma: "дворец", stressed: "дворе\u{0301}ц", posZh: "名词·阳", glossZh: "宫殿"),
                .init(id: "v2", lemma: "мрамор", stressed: "мра\u{0301}мор", posZh: "名词·阳", glossZh: "大理石"),
                .init(id: "v3", lemma: "пассажир", stressed: "пассажи\u{0301}р", posZh: "名词·阳", glossZh: "乘客"),
                .init(id: "v4", lemma: "экскурсия", stressed: "экску\u{0301}рсия", posZh: "名词·阴", glossZh: "参观，导览游")
            ],
            culturalTipZh: "莫斯科地铁环线（Кольцевая линия，5号线）的共青团站（Комсомольская）与马雅可夫斯基站（Маяковская）是公认的必看建筑地标。",
            quiz: .init(
                id: "q3",
                questionZh: "莫斯科地铁第一条线路是在哪一年开通的？",
                questionRu: "В каком году открылась первая линия московского метро?",
                options: ["1925 年", "1935 年", "1945 年"],
                correctIndex: 1,
                explanationZh: "原文第二句：Первая линия открылась в мае 1935 года。"
            )
        ),
        BilingualReadingArticle(
            id: "br-a2-spb-winter",
            level: .a2,
            categoryZh: "旅行见闻",
            categoryRu: "Путешествия",
            titleRu: "Зимний Санкт-Петербург",
            titleZh: "冬日的圣彼得堡",
            summaryZh: "漫步白雪覆盖的涅瓦大街与冬宫广场，积累季节描写、形容词配合与反身动词用法。",
            estimatedMinutes: 4,
            sentences: [
                .init(id: "s1", russian: "Зимой Санкт-Петербург превращается в настоящую северную сказку.", chinese: "冬天的圣彼得堡化作一座真正的北方童话之城。", noteZh: "превращаться в + 第四格：变成……"),
                .init(id: "s2", russian: "Снег мягко ложится на крыши старинных домов и набережные Невы.", chinese: "白雪轻柔地落在古老房屋的屋顶和涅瓦河堤岸上。"),
                .init(id: "s3", russian: "Вечером на Невском проспекте зажигаются тысячи золотых огней.", chinese: "傍晚，涅瓦大街上点亮了成千上万盏金色灯火。"),
                .init(id: "s4", russian: "После прогулки по морозу приятно зайти в уютное кафе или посетить Эрмитаж.", chinese: "在寒风中散步后，走进温馨的咖啡馆或参观冬宫十分惬意。"),
                .init(id: "s5", russian: "Хотя дни в декабре короткие, город сохраняет своё особенное очарование.", chinese: "尽管十二月的白昼很短，这座城市依然保持着独特的魅力。", noteZh: "хотя 表示让步“虽然，尽管”")
            ],
            keyVocab: [
                .init(id: "v1", lemma: "сказка", stressed: "ска\u{0301}зка", posZh: "名词·阴", glossZh: "童话"),
                .init(id: "v2", lemma: "набережная", stressed: "на\u{0301}бережная", posZh: "名词·阴", glossZh: "河岸，滨河路"),
                .init(id: "v3", lemma: "мороз", stressed: "моро\u{0301}з", posZh: "名词·阳", glossZh: "严寒，霜冻"),
                .init(id: "v4", lemma: "очарование", stressed: "очарова\u{0301}ние", posZh: "名词·中", glossZh: "魅力，韵味")
            ],
            culturalTipZh: "圣彼得堡纬度接近北纬 60°，因此夏季有浪漫的“白夜（белые ночи）”，而十二月白昼最短时只有约 5–6 小时。",
            quiz: .init(
                id: "q4",
                questionZh: "文中提到哪一条大街在傍晚会亮起成千上万盏灯火？",
                questionRu: "На каком проспекте вечером зажигаются тысячи огней?",
                options: ["阿尔巴特街", "涅瓦大街（Невский проспект）", "特维尔大街"],
                correctIndex: 1,
                explanationZh: "原文第三句：Вечером на Невском проспекте зажигаются тысячи золотых огней。"
            )
        ),

        // MARK: - B1 进阶
        BilingualReadingArticle(
            id: "br-b1-baikal",
            level: .b1,
            categoryZh: "自然地理",
            categoryRu: "Природа и география",
            titleRu: "Озеро Байкал: жемчужина Сибири",
            titleZh: "贝加尔湖：西伯利亚的明珠",
            summaryZh: "精读高考与专四常考的自然地理题材，掌握形容词最高级、数量表达与生态保护高频词。",
            estimatedMinutes: 5,
            sentences: [
                .init(id: "s1", russian: "Байкал — самое глубокое озеро на планете и крупнейший природный резервуар пресной воды.", chinese: "贝加尔湖是地球上最深的湖泊，也是最大的天然淡水库。", noteZh: "самое глубокое / крупнейший 两种最高级并列"),
                .init(id: "s2", russian: "Его максимальная глубина превышает тысячу шестьсот метров, а возраст оценивается в двадцать пять миллионов лет.", chinese: "它的最大深度超过 1600 米，湖龄估计达 2500 万年。"),
                .init(id: "s3", russian: "Вода в Байкале настолько прозрачная, что весной на глубине сорока метров можно увидеть камни на дне.", chinese: "贝加尔湖的湖水清澈见底，春天甚至能看清 40 米深处的湖底石头。", noteZh: "настолько ..., что ... 如此……以至于……"),
                .init(id: "s4", russian: "В этом уникальном водоёме обитает более тысячи видов животных и растений, которые не встречаются больше нигде.", chinese: "在这片独特的水域中栖息着上千种世界其他地方绝无仅有的动植物。"),
                .init(id: "s5", russian: "Сегодня экологи и местные жители вместе заботятся о том, чтобы сохранить чистоту озера для будущих поколений.", chinese: "如今，生态学家和当地居民共同努力，为子孙后代守护湖水的纯净。")
            ],
            keyVocab: [
                .init(id: "v1", lemma: "жемчужина", stressed: "жемчу\u{0301}жина", posZh: "名词·阴", glossZh: "明珠，珍珠"),
                .init(id: "v2", lemma: "пресный", stressed: "пре\u{0301}сный", posZh: "形容词", glossZh: "淡水的；无盐的"),
                .init(id: "v3", lemma: "прозрачный", stressed: "прозра\u{0301}чный", posZh: "形容词", glossZh: "透明的，清澈的"),
                .init(id: "v4", lemma: "поколение", stressed: "поколе\u{0301}ние", posZh: "名词·中", glossZh: "一代人，世代")
            ],
            culturalTipZh: "贝加尔湖储存了全球约五分之一的未冻结地表淡水；湖中特有的淡水海豹叫 байкальская нерпа，是当地最受欢迎的生态名片。",
            quiz: .init(
                id: "q5",
                questionZh: "文中提到春季在贝加尔湖能看清多少米深处的湖底石头？",
                questionRu: "На какой глубине весной можно увидеть камни на дне Байкала?",
                options: ["10 米", "40 米", "100 米"],
                correctIndex: 1,
                explanationZh: "原文第三句：на глубине сорока метров（40米深处）。"
            )
        ),
        BilingualReadingArticle(
            id: "br-b1-msu-campus",
            level: .b1,
            categoryZh: "校园留学",
            categoryRu: "Учёба и университет",
            titleRu: "Жизнь в кампусе МГУ",
            titleZh: "莫斯科国立大学校园生活",
            summaryZh: "直击留学与大学生活高频场景，熟悉形动词短语、学术词汇与时间从句表达。",
            estimatedMinutes: 5,
            sentences: [
                .init(id: "s1", russian: "Главное здание Московского государственного университета возвышается на Воробьёвых горах.", chinese: "莫斯科国立大学主楼巍然耸立在麻雀山之上。"),
                .init(id: "s2", russian: "Каждый год сюда приезжают студенты из десятков стран, чтобы изучать науку, литературу и иностранные языки.", chinese: "每年都有来自数十个国家的学生来到这里，研习科学、文学与外语。", noteZh: "чтобы + 不定式表示目的“为了……”"),
                .init(id: "s3", russian: "Утром в аудиториях проходят лекции и семинары, а днём многие занимаются в просторном читальном зале.", chinese: "上午教室里举行大课和研讨课，下午许多同学则在宽敞的阅览室里自习。"),
                .init(id: "s4", russian: "В свободное время студенты участвуют в научных кружках, спортивных секциях и музыкальных вечерах.", chinese: "课余时间，学生们参加学术社团、体育俱乐部和音乐晚会。"),
                .init(id: "s5", russian: "Такая атмосфера помогает не только получить глубокие знания, но и найти верных друзей на всю жизнь.", chinese: "这样的氛围不仅有助于获取深厚的知识，也能结识相伴一生的挚友。", noteZh: "не только ..., но и ... 不仅……而且……")
            ],
            keyVocab: [
                .init(id: "v1", lemma: "аудитория", stressed: "аудито\u{0301}рия", posZh: "名词·阴", glossZh: "教室，阶梯教室"),
                .init(id: "v2", lemma: "семинар", stressed: "семина\u{0301}р", posZh: "名词·阳", glossZh: "研讨课，讨论课"),
                .init(id: "v3", lemma: "просторный", stressed: "просто\u{0301}рный", posZh: "形容词", glossZh: "宽敞的"),
                .init(id: "v4", lemma: "атмосфера", stressed: "атмосфе\u{0301}ра", posZh: "名词·阴", glossZh: "氛围；大气层")
            ],
            culturalTipZh: "俄罗斯高校课程通常分为 лекция（教授主讲的大课）和 семинар（小班互动研讨课），期末口试（экзамен）往往需要现场抽题答辩。",
            quiz: .init(
                id: "q6",
                questionZh: "莫斯科国立大学主楼位于哪里？",
                questionRu: "Где расположено главное здание МГУ?",
                options: ["红场旁", "麻雀山（Воробьёвы горы）", "涅瓦河畔"],
                correctIndex: 1,
                explanationZh: "原文第一句：возвышается на Воробьёвых горах（耸立在麻雀山上）。"
            )
        ),

        // MARK: - B2 冲刺
        BilingualReadingArticle(
            id: "br-b2-gagarin",
            level: .b2,
            categoryZh: "科技历史",
            categoryRu: "Наука и история",
            titleRu: "Гагарин и космическое «Поехали!»",
            titleZh: "加加林与太空第一声“出发！”",
            summaryZh: "B2 / 专四专八级别科技历史精读，训练复合句解析、副动词短语与正式书面语体。",
            estimatedMinutes: 6,
            sentences: [
                .init(id: "s1", russian: "Двенадцатого апреля 1961 года Юрий Гагарин совершил первый в истории человечества орбитальный космический полёт.", chinese: "1961 年 4 月 12 日，尤里·加加林完成了人类历史上首次轨道太空飞行。", noteZh: "日期作时间状语用第二格：Двенадцатого апреля"),
                .init(id: "s2", russian: "Перед стартом корабля «Восток-1» он произнёс короткое, но ставшее легендарным слово: «Поехали!»", chinese: "在“东方一号”飞船点火前，他说出了一句简短却载入史册的话：“出发吧！”"),
                .init(id: "s3", russian: "Полёт длился сто восемь минут, за которые корабль полностью обогнул земной шар.", chinese: "这次飞行持续了 108 分钟，飞船在此期间完整绕地球飞行了一周。"),
                .init(id: "s4", russian: "Увидев планету из иллюминатора, космонавт восхитился её хрупкой голубой красотой и призвал беречь Землю.", chinese: "透过舷窗望见地球时，宇航员赞叹于她脆弱的蔚蓝之美，并呼吁人类珍爱地球。", noteZh: "Увидев 为完成体副动词“看见之后”"),
                .init(id: "s5", russian: "Это событие открыло новую эпоху в мировой науке и вдохновило целые поколения инженеров и исследователей.", chinese: "这一历史壮举开启了世界科学的新纪元，激励了整整几代工程师与探索者。")
            ],
            keyVocab: [
                .init(id: "v1", lemma: "совершить", stressed: "соверши\u{0301}ть", posZh: "动词·完", glossZh: "完成，实现（壮举/飞行）"),
                .init(id: "v2", lemma: "иллюминатор", stressed: "иллюмина\u{0301}тор", posZh: "名词·阳", glossZh: "舷窗"),
                .init(id: "v3", lemma: "хрупкий", stressed: "хру\u{0301}пкий", posZh: "形容词", glossZh: "脆弱的"),
                .init(id: "v4", lemma: "вдохновить", stressed: "вдохнови\u{0301}ть", posZh: "动词·完", glossZh: "激励，鼓舞")
            ],
            culturalTipZh: "每年 4 月 12 日是俄罗斯的宇航节（День космонавтики）。加加林那句 «Поехали!» 如今在日常俄语中也常用来俏皮地表示“我们开始吧/走起！”。",
            quiz: .init(
                id: "q7",
                questionZh: "加加林乘坐“东方一号”飞船的首次太空飞行持续了多久？",
                questionRu: "Сколько минут длился первый космический полёт Юрия Гагарина?",
                options: ["68 分钟", "108 分钟", "180 分钟"],
                correctIndex: 1,
                explanationZh: "原文第三句：Полёт длился сто восемь минут（108 分钟）。"
            )
        ),
        BilingualReadingArticle(
            id: "br-b2-pushkin",
            level: .b2,
            categoryZh: "文学与语言",
            categoryRu: "Литература и язык",
            titleRu: "Пушкин и рождение современного русского языка",
            titleZh: "普希金与现代俄语的诞生",
            summaryZh: "深入俄罗斯文学之魂，体会书面语与口语融合的优雅表达，攻克 B2/ТРКИ-2 文化阅读题。",
            estimatedMinutes: 6,
            sentences: [
                .init(id: "s1", russian: "Александра Сергеевича Пушкина по праву называют создателем современного русского литературного языка.", chinese: "亚历山大·谢尔盖耶维奇·普希金当之无愧地被誉为现代俄语标准文学语言的缔造者。", noteZh: "по праву：理所当然地，当之无愧地"),
                .init(id: "s2", russian: "До него книжная речь часто казалась тяжёлой и далёкой от живого народного общения.", chinese: "在他之前，书面语往往显得晦涩沉重，与鲜活的民间口语相去甚远。"),
                .init(id: "s3", russian: "Пушкин сумел соединить точность мысли, музыкальность стиха и естественную простоту разговорной речи.", chinese: "普希金巧妙地将思想的精准、诗句的韵律与日常口语的自然质朴融为一体。"),
                .init(id: "s4", russian: "Его поэмы, повести и сказки до сих пор легко читаются без перевода на новый лад.", chinese: "他的长诗、中篇小说与童话至今无需改写就能被现代读者轻松读懂。"),
                .init(id: "s5", russian: "Неудивительно, что день рождения поэта — шестое июня — отмечается во всём мире как День русского языка.", chinese: "无怪乎诗人的诞辰——六月六日——在全世界被定为“国际俄语日”。")
            ],
            keyVocab: [
                .init(id: "v1", lemma: "создатель", stressed: "созда\u{0301}тель", posZh: "名词·阳", glossZh: "缔造者，创造者"),
                .init(id: "v2", lemma: "речь", stressed: "речь", posZh: "名词·阴", glossZh: "言语，措辞，演讲"),
                .init(id: "v3", lemma: "простота", stressed: "простота\u{0301}", posZh: "名词·阴", glossZh: "质朴，简洁"),
                .init(id: "v4", lemma: "отмечаться", stressed: "отмеча\u{0301}ться", posZh: "动词·未", glossZh: "被庆祝，被纪念")
            ],
            culturalTipZh: "联合国将普希金诞辰 6 月 6 日定为“联合国俄语日（День русского языка）”。在俄罗斯，甚至有一句家喻户晓的名言：«Пушкин — наше всё»（普希金是我们的一切）。",
            quiz: .init(
                id: "q8",
                questionZh: "国际俄语日（普希金诞辰）是每年的哪一天？",
                questionRu: "Когда отмечается День русского языка?",
                options: ["4 月 12 日", "6 月 6 日", "9 月 1 日"],
                correctIndex: 1,
                explanationZh: "原文第五句：день рождения поэта — шестое июня — отмечается во всём мире как День русского языка。"
            )
        )
    ]
}
