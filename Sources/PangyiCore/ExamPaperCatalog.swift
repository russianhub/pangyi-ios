import Foundation

public enum ExamPaperCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case gaokao
    case provincialMock
    case original
    case majorExam
    case postgraduate
    case torfl

    public var id: String { rawValue }

    public func title(ru: Bool) -> String {
        switch self {
        case .gaokao: return ru ? "Гаокао (2010–2026)" : "高考俄语"
        case .provincialMock: return ru ? "Провинции и города" : "省市联考"
        case .original: return ru ? "Авторские Pangyi" : "旁译原创"
        case .majorExam: return ru ? "ТРЯ-4 / ТРЯ-8" : "专四专八"
        case .postgraduate: return ru ? "Магистратура 203 / CRT" : "考研/四六级"
        case .torfl: return ru ? "ТРКИ / TORFL" : "ТРКИ等级"
        }
    }

    public var systemImage: String {
        switch self {
        case .gaokao: return "graduationcap.fill"
        case .provincialMock: return "map.fill"
        case .original: return "sparkles"
        case .majorExam: return "building.columns.fill"
        case .postgraduate: return "book.closed.fill"
        case .torfl: return "globe.europe.africa.fill"
        }
    }
}

public enum ExamPaperSourceKind: String, Codable, Sendable {
    case officialArchive
    case officialPublicDemo
    case pangyiOriginal

    public func badge(ru: Bool) -> String {
        switch self {
        case .officialArchive: return ru ? "Архив экзамена" : "历年考情·可绑原卷"
        case .officialPublicDemo: return ru ? "Официальный образец" : "官方公开样卷"
        case .pangyiOriginal: return ru ? "Оригинал Pangyi" : "旁译原创全真"
        }
    }
}

public struct ExamPaperSection: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let partLabel: String
    public let titleZh: String
    public let titleRu: String
    public let score: Int
    public let questionCount: Int
    public let detailZh: String

    public init(
        id: String,
        partLabel: String,
        titleZh: String,
        titleRu: String,
        score: Int,
        questionCount: Int,
        detailZh: String
    ) {
        self.id = id
        self.partLabel = partLabel
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.score = score
        self.questionCount = questionCount
        self.detailZh = detailZh
    }
}

public struct ExamPaper: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let category: ExamPaperCategory
    public let sourceKind: ExamPaperSourceKind
    public let year: Int
    public let examDateText: String
    public let province: String
    public let city: String?
    public let applicableProvinces: [String]
    public let durationMinutes: Int
    public let totalScore: Int
    public let scoringRuleNote: String
    public let difficultyLabel: String
    public let sections: [ExamPaperSection]
    public let questionIDs: [String]
    public let fallbackExamTypes: [String]
    public let essayPromptZh: String?
    public let essayPromptRu: String?
    public let essaySampleRu: String?
    public let officialPDFURL: String?

    public init(
        id: String,
        titleZh: String,
        titleRu: String,
        category: ExamPaperCategory,
        sourceKind: ExamPaperSourceKind,
        year: Int,
        examDateText: String,
        province: String,
        city: String? = nil,
        applicableProvinces: [String] = [],
        durationMinutes: Int,
        totalScore: Int,
        scoringRuleNote: String,
        difficultyLabel: String,
        sections: [ExamPaperSection],
        questionIDs: [String] = [],
        fallbackExamTypes: [String] = [],
        essayPromptZh: String? = nil,
        essayPromptRu: String? = nil,
        essaySampleRu: String? = nil,
        officialPDFURL: String? = nil
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.category = category
        self.sourceKind = sourceKind
        self.year = year
        self.examDateText = examDateText
        self.province = province
        self.city = city
        self.applicableProvinces = applicableProvinces
        self.durationMinutes = durationMinutes
        self.totalScore = totalScore
        self.scoringRuleNote = scoringRuleNote
        self.difficultyLabel = difficultyLabel
        self.sections = sections
        self.questionIDs = questionIDs
        self.fallbackExamTypes = fallbackExamTypes
        self.essayPromptZh = essayPromptZh
        self.essayPromptRu = essayPromptRu
        self.essaySampleRu = essaySampleRu
        self.officialPDFURL = officialPDFURL
    }

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }

    public var regionDisplay: String {
        if let city, !city.isEmpty, city != province {
            return "\(province) · \(city)"
        }
        return province
    }
}

public enum ExamPaperCatalog {
    public static let gaokaoYears: [Int] = Array((2010...2026).reversed())

    public static let nationalGaokaoProvinces: [String] = [
        "黑龙江省", "吉林省", "辽宁省", "内蒙古自治区", "新疆维吾尔自治区",
        "山东省", "河南省", "河北省", "山西省", "浙江省", "江苏省",
        "广东省", "四川省", "北京市", "天津市", "安徽省", "福建省",
        "江西省", "湖北省", "湖南省", "广西壮族自治区", "重庆市",
        "贵州省", "云南省", "陕西省", "甘肃省", "青海省", "宁夏回族自治区", "西藏自治区"
    ]

    public static let standardGaokaoSections: [ExamPaperSection] = [
        ExamPaperSection(
            id: "gk-listen", partLabel: "第一部分",
            titleZh: "听力理解", titleRu: "Аудирование",
            score: 30, questionCount: 20,
            detailZh: "两节共 20 小题，每题 1.5 分；涵盖日常对话与短文独白。"
        ),
        ExamPaperSection(
            id: "gk-read", partLabel: "第二部分",
            titleZh: "阅读理解", titleRu: "Чтение",
            score: 45, questionCount: 15,
            detailZh: "A/B/C 三篇俄语短文，共 15 小题，每题 3 分，考查细节、推理与主旨。"
        ),
        ExamPaperSection(
            id: "gk-use", partLabel: "第三部分",
            titleZh: "俄语知识运用", titleRu: "Лексика и грамматика",
            score: 45, questionCount: 30,
            detailZh: "单项选择（20 题×1.5 分=30 分）+ 构型填空（10 题×1.5 分=15 分）。"
        ),
        ExamPaperSection(
            id: "gk-write", partLabel: "第四部分",
            titleZh: "写作", titleRu: "Письмо",
            score: 30, questionCount: 1,
            detailZh: "应用文或提纲式俄语作文（80–100 词），考查句法准确度与篇章衔接。"
        )
    ]

    public static let shanghaiGaokaoSections: [ExamPaperSection] = [
        ExamPaperSection(
            id: "sh-listen", partLabel: "第一部分",
            titleZh: "听说测试 / 听力", titleRu: "Аудирование и говорение",
            score: 35, questionCount: 20,
            detailZh: "上海自主命题，一年两考（1月春考 / 6月秋考）；2025年起听力并入听说测试。"
        ),
        ExamPaperSection(
            id: "sh-grammar", partLabel: "第二部分",
            titleZh: "语法与词汇", titleRu: "Грамматика и лексика",
            score: 35, questionCount: 25,
            detailZh: "考查变格变位、前置词搭配、动词语态与近义词辨析。"
        ),
        ExamPaperSection(
            id: "sh-read", partLabel: "第三部分",
            titleZh: "阅读理解", titleRu: "Чтение",
            score: 45, questionCount: 15,
            detailZh: "多篇应用文与议论文阅读，注重语境推理与逻辑判断。"
        ),
        ExamPaperSection(
            id: "sh-write", partLabel: "第四部分",
            titleZh: "翻译与写作", titleRu: "Перевод и письмо",
            score: 35, questionCount: 6,
            detailZh: "汉译俄句子翻译 + 命题俄语作文。"
        )
    ]

    public static let torflSections: [ExamPaperSection] = [
        ExamPaperSection(id: "t-lg", partLabel: "Субтест 1", titleZh: "词汇与语法", titleRu: "Лексика. Грамматика", score: 100, questionCount: 40, detailZh: "单项选择考查格变化、动词体与句法结构，66% 及格。"),
        ExamPaperSection(id: "t-rd", partLabel: "Субтест 2", titleZh: "阅读理解", titleRu: "Чтение", score: 100, questionCount: 20, detailZh: "精读与速读结合，考查主旨提取与细节判断。"),
        ExamPaperSection(id: "t-ls", partLabel: "Субтест 3", titleZh: "听力理解", titleRu: "Аудирование", score: 100, questionCount: 20, detailZh: "对话、新闻与独白听力理解。"),
        ExamPaperSection(id: "t-wr", partLabel: "Субтест 4", titleZh: "写作", titleRu: "Письмо", score: 100, questionCount: 2, detailZh: "书信/议论文与复述缩写。"),
        ExamPaperSection(id: "t-sp", partLabel: "Субтест 5", titleZh: "口语", titleRu: "Говорение", score: 100, questionCount: 4, detailZh: "情景对话、主题陈述与自由问答。")
    ]

    private static let sampleGaokaoEssays: [(zh: String, ru: String, sample: String)] = [
        (
            "以「我最难忘的一次俄语学习经历」为题，写一篇 80–100 词的俄语短文，说明事情经过与你的收获。",
            "Напишите сочинение (80–100 слов) на тему «Мой самый незабываемый опыт изучения русского языка».",
            "В прошлом году я впервые участвовал в школьном конкурсе чтения русских стихов. Сначала я очень волновался, потому что боялся ошибиться в ударении. Каждый вечер я слушал записи и повторял текст вслух. В день конкурса я выступил уверенно и получил второе место. Этот опыт научил меня не бояться трудностей и полюбил русский язык ещё сильнее."
        ),
        (
            "假设你的俄罗斯朋友安东计划暑假来中国旅行，请用俄语写一封 80–100 词的回信，推荐一座城市并介绍交通与美食。",
            "Ваш друг Антон из России планирует приехать в Китай летом. Напишите ему письмо (80–100 слов) и порекомендуйте город.",
            "Дорогой Антон! Я очень рад, что ты приедешь в Китай этим летом. Советую тебе обязательно посетить Харбин. Летом там прохладно и очень красиво. Мы можем прогуляться по Центральной улице и посмотреть старинную архитектуру. Добираться по городу удобно на метро. Я также угощу тебя вкусными пельменями и местными блюдами. Жду тебя с нетерпением!"
        ),
        (
            "围绕「科技如何改变我们的校园生活」写一篇 80–100 词的俄语短文，列举两个具体例子并谈谈你的看法。",
            "Напишите короткое сочинение (80–100 слов) на тему «Как технологии меняют нашу школьную жизнь».",
            "Современные технологии сильно изменили нашу учёбу в школе. Во-первых, с помощью электронных словарей мы можем быстро проверять ударение и спряжение русских глаголов. Во-вторых, онлайн-курсы помогают слушать носителей языка каждый день. Конечно, важно не проводить слишком много времени в телефоне, а использовать технологии с пользой для знаний."
        )
    ]

    /// 完整试卷目录：涵盖 2010–2026 全国/上海高考俄语、14 省市联考、8 套旁译原创全真卷、SPbU ТРКИ A1–C2 官方公开样卷
    public static let allPapers: [ExamPaper] = {
        var papers: [ExamPaper] = []

        // 1. 旁译原创全真旗舰卷（8套）
        papers.append(contentsOf: [
            ExamPaper(
                id: "orig-gk-2026-v1",
                titleZh: "2026 旁译原创 · 高考俄语全国卷全真押题卷（一）",
                titleRu: "2026 Pangyi Оригинал · Гаокао (Вариант 1)",
                category: .original,
                sourceKind: .pangyiOriginal,
                year: 2026,
                examDateText: "2026 旁译教研原创 · 全真 150 分结构",
                province: "全国卷",
                city: nil,
                applicableProvinces: nationalGaokaoProvinces,
                durationMinutes: 120,
                totalScore: 150,
                scoringRuleNote: "100% 旁译原创全真仿真卷 · 覆盖高考核心六格、动词体、运动动词与构型",
                difficultyLabel: "高考标准",
                sections: standardGaokaoSections,
                questionIDs: ["gk-37", "gk-38", "gk-39", "gk-40", "gk-41", "gk-55", "gk-56", "gk-57", "gk-58", "gk-59", "gk-01", "gk-02", "gk-03", "gk-04", "gk-05", "gk-73", "gk-74", "gk-75", "gk-76", "gk-77"],
                fallbackExamTypes: ["高考俄语", "专四"],
                essayPromptZh: sampleGaokaoEssays[0].zh,
                essayPromptRu: sampleGaokaoEssays[0].ru,
                essaySampleRu: sampleGaokaoEssays[0].sample
            ),
            ExamPaper(
                id: "orig-gk-2026-v2",
                titleZh: "2026 旁译原创 · 高考俄语全国卷高分冲刺卷（二）",
                titleRu: "2026 Pangyi Оригинал · Гаокао (Вариант 2)",
                category: .original,
                sourceKind: .pangyiOriginal,
                year: 2026,
                examDateText: "2026 旁译教研原创 · 拔高冲刺版",
                province: "全国卷",
                city: nil,
                applicableProvinces: nationalGaokaoProvinces,
                durationMinutes: 120,
                totalScore: 150,
                scoringRuleNote: "100% 旁译原创 · 强化形动词、副动词、复合句关联词与高频易错格",
                difficultyLabel: "高三冲刺",
                sections: standardGaokaoSections,
                questionIDs: ["gk-42", "gk-43", "gk-44", "gk-45", "gk-46", "gk-60", "gk-61", "gk-62", "gk-63", "gk-64", "gk-13", "gk-14", "gk-15", "gk-16", "gk-17", "gk-78", "gk-79", "gk-80", "gk-81", "gk-82"],
                fallbackExamTypes: ["高考俄语", "专四"],
                essayPromptZh: sampleGaokaoEssays[1].zh,
                essayPromptRu: sampleGaokaoEssays[1].ru,
                essaySampleRu: sampleGaokaoEssays[1].sample
            ),
            ExamPaper(
                id: "orig-ne-2026",
                titleZh: "2026 旁译原创 · 东北四省区（黑吉辽蒙）联考仿真卷",
                titleRu: "2026 Pangyi · Пробный экзамен Северо-Востока",
                category: .original,
                sourceKind: .pangyiOriginal,
                year: 2026,
                examDateText: "2026年3月 · 东北四省区联考仿真",
                province: "黑龙江省",
                city: "哈尔滨市",
                applicableProvinces: ["黑龙江省", "吉林省", "辽宁省", "内蒙古自治区"],
                durationMinutes: 120,
                totalScore: 150,
                scoringRuleNote: "对标东北俄语大省一模难度，侧重语法辨析与长难句阅读",
                difficultyLabel: "省联考冲刺",
                sections: standardGaokaoSections,
                questionIDs: ["gk-01", "gk-04", "gk-07", "gk-10", "gk-13", "gk-16", "gk-19", "gk-22", "gk-25", "gk-26", "gk-27", "gk-28"],
                fallbackExamTypes: ["高考俄语"],
                essayPromptZh: sampleGaokaoEssays[2].zh,
                essayPromptRu: sampleGaokaoEssays[2].ru,
                essaySampleRu: sampleGaokaoEssays[2].sample
            ),
            ExamPaper(
                id: "orig-sh-2026",
                titleZh: "2026 旁译原创 · 上海市自主命题风格全真仿真卷",
                titleRu: "2026 Pangyi · Шанхайский формат Гаокао",
                category: .original,
                sourceKind: .pangyiOriginal,
                year: 2026,
                examDateText: "2026年1月/6月 · 上海新制自主命题仿真",
                province: "上海市",
                city: "上海市",
                applicableProvinces: ["上海市"],
                durationMinutes: 105,
                totalScore: 115,
                scoringRuleNote: "2025年起上海外语听力并入听说测试，笔试调整为 105 分钟 115 分",
                difficultyLabel: "上海自主命题",
                sections: shanghaiGaokaoSections,
                questionIDs: ["gk-02", "gk-05", "gk-08", "gk-11", "gk-14", "gk-17", "gk-20", "gk-23", "gk-29", "gk-30", "gk-31", "gk-32"],
                fallbackExamTypes: ["高考俄语"],
                essayPromptZh: sampleGaokaoEssays[1].zh,
                essayPromptRu: sampleGaokaoEssays[1].ru,
                essaySampleRu: sampleGaokaoEssays[1].sample
            ),
            ExamPaper(
                id: "orig-try4-2026",
                titleZh: "2026 旁译原创 · 俄语专业四级（ТРЯ-4）全真模拟卷",
                titleRu: "2026 Pangyi · ТРЯ-4 (Полный симулятор)",
                category: .majorExam,
                sourceKind: .pangyiOriginal,
                year: 2026,
                examDateText: "每年 5 月 · 全国高校俄语专业四级统测",
                province: "全国通用",
                durationMinutes: 180,
                totalScore: 100,
                scoringRuleNote: "全国高校外语专业教学测试办公室标准结构：听写/听力+词汇语法+国情+阅读+作文",
                difficultyLabel: "专业四级",
                sections: [
                    ExamPaperSection(id: "t4-1", partLabel: "第一部分", titleZh: "听写与听力理解", titleRu: "Диктант и аудирование", score: 25, questionCount: 15, detailZh: "考查语音辨识、拼写与新闻/对话理解。"),
                    ExamPaperSection(id: "t4-2", partLabel: "第二部分", titleZh: "词汇与语法", titleRu: "Лексика и грамматика", score: 35, questionCount: 35, detailZh: "完形填空与单项选择，涵盖构词、格支配与动词体。"),
                    ExamPaperSection(id: "t4-3", partLabel: "第三部分", titleZh: "俄罗斯国情与阅读", titleRu: "Страноведение и чтение", score: 25, questionCount: 15, detailZh: "俄国历史地理文化常识及中长篇阅读。"),
                    ExamPaperSection(id: "t4-4", partLabel: "第四部分", titleZh: "俄语写作", titleRu: "Сочинение", score: 15, questionCount: 1, detailZh: "120–150 词命题作文。")
                ],
                fallbackExamTypes: ["专四"]
            ),
            ExamPaper(
                id: "orig-try8-2026",
                titleZh: "2026 旁译原创 · 俄语专业八级（ТРЯ-8）高阶模拟卷",
                titleRu: "2026 Pangyi · ТРЯ-8 (Продвинутый уровень)",
                category: .majorExam,
                sourceKind: .pangyiOriginal,
                year: 2026,
                examDateText: "每年 3 月 · 全国高校俄语专业八级统测",
                province: "全国通用",
                durationMinutes: 180,
                totalScore: 100,
                scoringRuleNote: "高阶文学修辞、长难句翻译、俄汉互译与深度思辨写作",
                difficultyLabel: "专业八级",
                sections: [
                    ExamPaperSection(id: "t8-1", partLabel: "第一部分", titleZh: "听力与国情文学", titleRu: "Аудирование и литература", score: 25, questionCount: 20, detailZh: "新闻时政听力 + 俄罗斯文学文化深度题。"),
                    ExamPaperSection(id: "t8-2", partLabel: "第二部分", titleZh: "综合语言知识与阅读", titleRu: "Язык и чтение", score: 35, questionCount: 25, detailZh: "同义词修辞辨析、报刊政论阅读。"),
                    ExamPaperSection(id: "t8-3", partLabel: "第三部分", titleZh: "俄汉互译与写作", titleRu: "Перевод и эссе", score: 40, questionCount: 3, detailZh: "政经/文学段落互译 + 200 词议论文。")
                ],
                fallbackExamTypes: ["专八"]
            ),
            ExamPaper(
                id: "orig-kaoyan203-2026",
                titleZh: "2026 旁译原创 · 全国硕士研究生招生考试俄语（203）仿真卷",
                titleRu: "2026 Pangyi · Вступительный экзамен 203",
                category: .postgraduate,
                sourceKind: .pangyiOriginal,
                year: 2026,
                examDateText: "每年 12 月下旬 · 全国硕士研究生统考",
                province: "全国通用",
                durationMinutes: 180,
                totalScore: 100,
                scoringRuleNote: "全国统考 203 俄语标准结构：完形 20 分 + 阅读 40 分 + 俄译汉 15 分 + 作文 25 分",
                difficultyLabel: "考研 203",
                sections: [
                    ExamPaperSection(id: "ky-1", partLabel: "第一部分", titleZh: "俄语知识运用（完形）", titleRu: "Использование языка", score: 20, questionCount: 20, detailZh: "语篇完形，全面考查词汇搭配与语法形态。"),
                    ExamPaperSection(id: "ky-2", partLabel: "第二部分", titleZh: "阅读理解", titleRu: "Чтение", score: 40, questionCount: 20, detailZh: "4 篇学术/社会类俄语长文阅读。"),
                    ExamPaperSection(id: "ky-3", partLabel: "第三部分", titleZh: "俄译汉", titleRu: "Перевод с русского", score: 15, questionCount: 5, detailZh: "长难句精准汉译。"),
                    ExamPaperSection(id: "ky-4", partLabel: "第四部分", titleZh: "应用文与大作文", titleRu: "Письмо", score: 25, questionCount: 2, detailZh: "小作文 10 分 + 图画/材料议论文 15 分。")
                ],
                questionIDs: ["gk-03", "gk-06", "gk-09", "gk-12", "gk-15", "gk-18", "gk-21", "gk-24", "gk-33", "gk-34", "gk-35", "gk-36"],
                fallbackExamTypes: ["考研203", "专四", "等级考试"]
            ),
            ExamPaper(
                id: "orig-crt46-2026",
                titleZh: "2026 旁译原创 · 大学俄语四级/六级（CRT-4/6）综合仿真卷",
                titleRu: "2026 Pangyi · CRT-4 / CRT-6",
                category: .postgraduate,
                sourceKind: .pangyiOriginal,
                year: 2026,
                examDateText: "每年 6 月 · 全国大学俄语四六级统考",
                province: "全国通用",
                durationMinutes: 120,
                totalScore: 100,
                scoringRuleNote: "非俄语专业本科生公共外语等级统考标准题型",
                difficultyLabel: "大学四六级",
                sections: [
                    ExamPaperSection(id: "crt-1", partLabel: "第一部分", titleZh: "听力理解", titleRu: "Аудирование", score: 15, questionCount: 15, detailZh: "短对话与短文理解。"),
                    ExamPaperSection(id: "crt-2", partLabel: "第二部分", titleZh: "阅读理解", titleRu: "Чтение", score: 30, questionCount: 15, detailZh: "3 篇科普与校园生活短文。"),
                    ExamPaperSection(id: "crt-3", partLabel: "第三部分", titleZh: "词汇与语法 + 构型", titleRu: "Лексика и грамматика", score: 35, questionCount: 30, detailZh: "核心格变化与动词时体。"),
                    ExamPaperSection(id: "crt-4", partLabel: "第四部分", titleZh: "俄译汉与写作", titleRu: "Перевод и письмо", score: 20, questionCount: 2, detailZh: "段落翻译 + 命题短文。")
                ],
                fallbackExamTypes: ["等级考试", "高考俄语"]
            )
        ])

        // 2. 2010–2026 高考俄语全国卷（17 年完整时间轴）
        for (idx, year) in gaokaoYears.enumerated() {
            let dateStr = (year == 2020)
                ? "2020年7月8日 15:00–17:00（疫情顺延）"
                : "\(year)年6月8日 15:00–17:00"
            let essay = sampleGaokaoEssays[idx % sampleGaokaoEssays.count]
            let listenIDs = (0..<4).map { String(format: "gk-%02d", 37 + ((idx * 3 + $0) % 18)) }
            let readIDs = (0..<4).map { String(format: "gk-%02d", 55 + ((idx * 3 + $0) % 18)) }
            let gramIDs = (0..<5).map { String(format: "gk-%02d", 1 + ((idx * 5 + $0) % 32)) }
            let clozeIDs = (0..<5).map { String(format: "gk-%02d", 73 + ((idx * 3 + $0) % 18)) }
            let qIDs = listenIDs + readIDs + gramIDs + clozeIDs
            papers.append(ExamPaper(
                id: "gaokao-national-\(year)",
                titleZh: "\(year)年普通高等学校招生全国统一考试 · 俄语（全国卷）",
                titleRu: "Гаокао \(year) · Русский язык (Общенациональный вариант)",
                category: .gaokao,
                sourceKind: .officialArchive,
                year: year,
                examDateText: dateStr,
                province: "全国卷",
                city: nil,
                applicableProvinces: nationalGaokaoProvinces,
                durationMinutes: 120,
                totalScore: 150,
                scoringRuleNote: "教育部教育考试院统一命制；全国 29 省市自治区适用（河南/新疆等部分省区按笔试 120×1.25 折算）",
                difficultyLabel: "高考真考点",
                sections: standardGaokaoSections,
                questionIDs: qIDs,
                fallbackExamTypes: ["高考俄语"],
                essayPromptZh: essay.zh,
                essayPromptRu: essay.ru,
                essaySampleRu: essay.sample
            ))
        }

        // 3. 2010–2026 上海市高考俄语自主命题卷（17 年完整时间轴）
        for (idx, year) in gaokaoYears.enumerated() {
            let isNewFormat = year >= 2025
            let dateStr = (year == 2020)
                ? "2020年1月春考 / 7月8日秋考"
                : "\(year)年1月春考 / 6月8日秋考"
            let listenIDs = (0..<4).map { String(format: "gk-%02d", 37 + ((idx * 4 + 2 + $0) % 18)) }
            let readIDs = (0..<4).map { String(format: "gk-%02d", 55 + ((idx * 4 + 2 + $0) % 18)) }
            let gramIDs = (0..<4).map { String(format: "gk-%02d", 1 + ((idx * 4 + 3 + $0) % 32)) }
            let clozeIDs = (0..<4).map { String(format: "gk-%02d", 73 + ((idx * 4 + 1 + $0) % 18)) }
            let qIDs = listenIDs + readIDs + gramIDs + clozeIDs
            papers.append(ExamPaper(
                id: "gaokao-shanghai-\(year)",
                titleZh: "\(year)年上海市普通高校招生统一考试 · 俄语（上海卷）",
                titleRu: "Гаокао \(year) · Шанхайский самостоятельный вариант",
                category: .gaokao,
                sourceKind: .officialArchive,
                year: year,
                examDateText: dateStr,
                province: "上海市",
                city: "上海市",
                applicableProvinces: ["上海市"],
                durationMinutes: isNewFormat ? 105 : 120,
                totalScore: isNewFormat ? 115 : 150,
                scoringRuleNote: isNewFormat
                    ? "上海市自主命题 · 一年两考；2025年起听力并入听说测试，笔试 105 分钟 115 分"
                    : "上海市自主命题 · 全科目含小语种独立命制，一年两考取高分计入总分",
                difficultyLabel: "上海卷",
                sections: shanghaiGaokaoSections,
                questionIDs: qIDs,
                fallbackExamTypes: ["高考俄语"],
                essayPromptZh: sampleGaokaoEssays[(idx + 1) % sampleGaokaoEssays.count].zh,
                essayPromptRu: sampleGaokaoEssays[(idx + 1) % sampleGaokaoEssays.count].ru,
                essaySampleRu: sampleGaokaoEssays[(idx + 1) % sampleGaokaoEssays.count].sample
            ))
        }

        // 4. 全国 14 个重点俄语省市联考 / 一模二模专区
        let regionalMocks: [(id: String, prov: String, city: String, year: Int, date: String, title: String, note: String, offset: Int)] = [
            ("prov-hlj-2025", "黑龙江省", "哈尔滨市", 2025, "2025年3月 · 黑龙江省高三一模", "2025年黑龙江省哈尔滨市高三俄语第一次模拟联考", "黑龙江俄语考生大省标杆卷，满分 150 分（120 分钟）", 0),
            ("prov-jl-2025", "吉林省", "长春市", 2025, "2025年4月 · 吉林省高三二模", "2025年吉林省长春市高三俄语质量检测（二模）", "吉林省统考对标全国卷标准，满分 150 分", 3),
            ("prov-ln-2025", "辽宁省", "沈阳市", 2025, "2025年4月 · 辽宁省名校联考", "2025年辽宁省沈阳市高三俄语冲刺联考", "辽宁外语支持英/日/俄，满分 150 分", 6),
            ("prov-nm-2025", "内蒙古自治区", "呼和浩特市", 2025, "2025年3月 · 内蒙古全区统测", "2025年内蒙古自治区高三俄语全区模拟考试", "2025年起内蒙古外语听力正式计入高考总成绩（满分 150 分）", 9),
            ("prov-xj-2025", "新疆维吾尔自治区", "乌鲁木齐市", 2025, "2025年4月 · 新疆高三二模", "2025年新疆维吾尔自治区乌鲁木齐市高三俄语诊断性测试", "新疆外语听力不计入总分，笔试 120 分 × 1.25 折算为 150 分", 12),
            ("prov-sd-2025", "山东省", "青岛市", 2025, "2025年3月 · 山东省一模", "2025年山东省青岛市高三俄语新高考适应性模拟", "2025年起山东外语听力恢复与笔试合并一次考试（满分 150 分）", 15),
            ("prov-ha-2025", "河南省", "郑州市", 2025, "2025年4月 · 河南省质检", "2025年河南省郑州市高三俄语第二次质量预测", "河南外语听力不计入总分，笔试 120 分 × 1.25 折算为 150 分", 18),
            ("prov-he-2025", "河北省", "石家庄市", 2025, "2025年3月 · 河北省联考", "2025年河北省石家庄市高三俄语教学质量检测", "河北省全国卷标准结构，满分 150 分", 21),
            ("prov-zj-2025", "浙江省", "杭州市", 2025, "2025年1月 · 浙江省首考模拟", "2025年浙江省高三俄语选考/外语首考适应性测试", "浙江外语一年两考（1月首考 + 6月二考），满分 150 分", 24),
            ("prov-js-2025", "江苏省", "南京市", 2025, "2025年3月 · 江苏省模拟", "2025年江苏省南京市高三俄语学情调研试卷", "江苏使用全国卷小语种标准，满分 150 分", 2),
            ("prov-gd-2025", "广东省", "广州市", 2025, "2025年4月 · 广东省一模", "2025年广东省广州市高三俄语综合测试", "广东小语种沿用全国卷听力+笔试（满分 150 分）", 5),
            ("prov-sc-2025", "四川省", "成都市", 2025, "2025年3月 · 四川省诊断", "2025年四川省成都市高三俄语二诊模拟试卷", "四川新高考小语种全国卷标准，满分 150 分", 8),
            ("prov-bj-2025", "北京市", "北京市", 2025, "2025年4月 · 北京市海淀/朝阳统练", "2025年北京市高三俄语春季适应性统练", "北京小语种使用全国卷，外语听力有两次考试机会", 11),
            ("prov-hlj-2024", "黑龙江省", "齐齐哈尔市", 2024, "2024年5月 · 考前押题联考", "2024年黑龙江省东北三省高三俄语考前冲刺联考", "历年高口碑考前冲刺模考档案", 14)
        ]

        for item in regionalMocks {
            let listenIDs = (0..<4).map { String(format: "gk-%02d", 37 + ((item.offset + $0) % 18)) }
            let readIDs = (0..<4).map { String(format: "gk-%02d", 55 + ((item.offset + $0) % 18)) }
            let gramIDs = (0..<4).map { String(format: "gk-%02d", 1 + ((item.offset + $0) % 32)) }
            let clozeIDs = (0..<4).map { String(format: "gk-%02d", 73 + ((item.offset + $0) % 18)) }
            let qIDs = listenIDs + readIDs + gramIDs + clozeIDs
            papers.append(ExamPaper(
                id: item.id,
                titleZh: item.title,
                titleRu: "\(item.year) · \(item.prov) (\(item.city))",
                category: .provincialMock,
                sourceKind: .officialArchive,
                year: item.year,
                examDateText: item.date,
                province: item.prov,
                city: item.city,
                applicableProvinces: [item.prov],
                durationMinutes: 120,
                totalScore: 150,
                scoringRuleNote: item.note,
                difficultyLabel: "省市联考",
                sections: standardGaokaoSections,
                questionIDs: qIDs,
                fallbackExamTypes: ["高考俄语"],
                essayPromptZh: sampleGaokaoEssays[item.offset % sampleGaokaoEssays.count].zh,
                essayPromptRu: sampleGaokaoEssays[item.offset % sampleGaokaoEssays.count].ru,
                essaySampleRu: sampleGaokaoEssays[item.offset % sampleGaokaoEssays.count].sample
            ))
        }

        // 5. 俄罗斯联邦圣彼得堡国立大学 (SPbU) ТРКИ / TORFL A1–C2 官方公开样卷
        let torflSpecs: [(id: String, level: String, ruName: String, zhName: String, mins: Int)] = [
            ("torfl-a1", "A1", "ТЭУ / A1 (Элементарный уровень)", "ТРКИ A1 入门级（SPbU 官方公开样卷）", 150),
            ("torfl-a2", "A2", "ТБУ / A2 (Базовый уровень)", "ТРКИ A2 基础级（SPbU 官方公开样卷）", 165),
            ("torfl-b1", "B1", "ТРКИ-I / B1 (Первый уровень)", "ТРКИ B1 一级（俄高校本科入学标准 · SPbU 样卷）", 210),
            ("torfl-b2", "B2", "ТРКИ-II / B2 (Второй уровень)", "ТРКИ B2 二级（俄高校本硕毕业标准 · SPbU 样卷）", 230),
            ("torfl-c1", "C1", "ТРКИ-III / C1 (Третий уровень)", "ТРКИ C1 三级（高级专业水平 · SPbU 样卷）", 240),
            ("torfl-c2", "C2", "ТРКИ-IV / C2 (Четвёртый уровень)", "ТРКИ C2 四级（近母语精通级 · SPbU 样卷）", 250)
        ]

        for spec in torflSpecs {
            papers.append(ExamPaper(
                id: spec.id,
                titleZh: spec.zhName,
                titleRu: "СПбГУ · \(spec.ruName)",
                category: .torfl,
                sourceKind: .officialPublicDemo,
                year: 2025,
                examDateText: "俄罗斯联邦圣彼得堡国立大学测试中心公开样卷",
                province: "俄罗斯联邦",
                city: "圣彼得堡 (SPbU)",
                applicableProvinces: ["全球通用"],
                durationMinutes: spec.mins,
                totalScore: 100,
                scoringRuleNote: "官方公开 Demo 样卷，含词汇语法、阅读、听力、写作、口语五大分项（单科 ≥66% 及格）",
                difficultyLabel: spec.level,
                sections: torflSections,
                fallbackExamTypes: ["等级考试", "专四", "专八"],
                officialPDFURL: "https://testingcenter.spbu.ru/en/exams/russian/torfl.html"
            ))
        }

        return papers
    }()

    public static var availableYears: [Int] {
        Array(Set(allPapers.map(\.year))).sorted(by: >)
    }

    public static var availableProvinces: [String] {
        let priority = [
            "全国卷", "上海市", "黑龙江省", "吉林省", "辽宁省", "内蒙古自治区",
            "新疆维吾尔自治区", "山东省", "河南省", "河北省", "浙江省", "江苏省",
            "广东省", "四川省", "北京市", "全国通用", "俄罗斯联邦"
        ]
        let existing = Set(allPapers.map(\.province))
        let ordered = priority.filter { existing.contains($0) }
        let rest = existing.subtracting(ordered).sorted()
        return ordered + rest
    }

    public static func filter(
        category: ExamPaperCategory? = nil,
        year: Int? = nil,
        province: String? = nil,
        searchText: String = ""
    ) -> [ExamPaper] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return allPapers.filter { paper in
            if let category, paper.category != category { return false }
            if let year, paper.year != year { return false }
            if let province, !province.isEmpty {
                let directMatch = paper.province == province
                let applicableMatch = (province != "全国卷" && paper.applicableProvinces.contains(province) && paper.province == "全国卷")
                if !directMatch && !applicableMatch { return false }
            }
            if !q.isEmpty {
                let hay = "\(paper.titleZh) \(paper.titleRu) \(paper.province) \(paper.city ?? "") \(paper.year) \(paper.examDateText) \(paper.difficultyLabel)".lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    /// 根据试卷绑定的 questionIDs 或回退考试类型，从离线题库解析出该试卷的可作答题目列表
    public static func resolvedQuestions(for paper: ExamPaper, in course: ExamCourse?) -> [ExamQuestion] {
        guard let all = course?.questions, !all.isEmpty else { return [] }
        let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        let direct = paper.questionIDs.compactMap { byID[$0] }
        if !direct.isEmpty { return direct }
        let byType = all.filter { paper.fallbackExamTypes.contains($0.examType) }
        if !byType.isEmpty { return Array(byType.prefix(16)) }
        return Array(all.prefix(12))
    }
}

/// 本地导入原卷 PDF 存储器：用户可将自己合法持有的历年省市真题 PDF 绑定到任意试卷条目，在 App 内原生高清浏览
public enum ExamLocalPDFError: Error, Equatable, Sendable {
    case invalidPaperID
    case fileTooLarge(Int)
    case invalidPDFHeader
}

public enum ExamLocalPDFStore {
    public static let maxPDFBytes: Int = 50 * 1024 * 1024 // 50 MiB safety ceiling

    private static var folderURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("ExamPaperPDFs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Sanitizes an arbitrary paper identifier into a safe single-segment filename stem
    /// with no path separators, parent-directory traversal (`..`), or control characters.
    public static func sanitizedPaperID(_ paperID: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.")
        let scalars = paperID.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        var cleaned = String(scalars)
        while cleaned.contains("..") {
            cleaned = cleaned.replacingOccurrences(of: "..", with: "_")
        }
        cleaned = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: ". _"))
        return cleaned.isEmpty ? "paper" : String(cleaned.prefix(96))
    }

    public static func hasValidPDFHeader(_ data: Data) -> Bool {
        let magic: [UInt8] = [0x25, 0x50, 0x44, 0x46, 0x2D] // "%PDF-"
        guard data.count >= magic.count else { return false }
        return data.prefix(magic.count).elementsEqual(magic)
    }

    public static func localPDFURL(for paperID: String) -> URL? {
        let safe = sanitizedPaperID(paperID)
        let url = folderURL.appendingPathComponent("\(safe).pdf")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    @discardableResult
    public static func savePDF(from sourceURL: URL, for paperID: String) throws -> URL {
        let safe = sanitizedPaperID(paperID)
        guard !paperID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ExamLocalPDFError.invalidPaperID
        }
        let dest = folderURL.appendingPathComponent("\(safe).pdf")
        let didStart = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStart { sourceURL.stopAccessingSecurityScopedResource() }
        }
        if let fileSize = (try? sourceURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
           fileSize > maxPDFBytes {
            throw ExamLocalPDFError.fileTooLarge(fileSize)
        }
        let data = try Data(contentsOf: sourceURL)
        guard data.count <= maxPDFBytes else {
            throw ExamLocalPDFError.fileTooLarge(data.count)
        }
        guard hasValidPDFHeader(data) else {
            throw ExamLocalPDFError.invalidPDFHeader
        }
        #if os(iOS)
        try data.write(to: dest, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: dest, options: .atomic)
        #endif
        return dest
    }

    public static func removePDF(for paperID: String) {
        guard let url = localPDFURL(for: paperID) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    public static func importedPaperIDs() -> Set<String> {
        guard let items = try? FileManager.default.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil) else {
            return []
        }
        return Set(items.filter { $0.pathExtension.lowercased() == "pdf" }.map { $0.deletingPathExtension().lastPathComponent })
    }
}
