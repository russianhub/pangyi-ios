import XCTest
@testable import PangyiCore

final class ExamsCourseTests: XCTestCase {
    func testExamQuestionMatcherFindsQuestionsAndGrammarLessons() {
        let q = ExamQuestion(
            id: "ex-01", examType: "专四", paperLabelZh: "旁译原创示例", paperLabelRu: "Pangyi",
            year: 2026, topic: "cases", topicZh: "六格变化", topicRu: "Падежи",
            promptRu: "Я думаю о будущей профессии.", promptZh: "选择第六格",
            options: ["A", "B", "C", "D"], correctIndex: 0,
            explanationZh: "第六格", explanationRu: "Предложный", keywords: ["думать", "第六格"]
        )
        let lesson = GrammarLesson(
            id: "g-case6", titleZh: "第六格（前置格）", titleRu: "Предложный падеж",
            ruleZh: "думать о + 第六格", ruleRu: "думать о + П.п.",
            examples: [GrammarExample(ru: "Я думаю о профессии.", zh: "我在想职业。")],
            questions: []
        )
        let result = ExamQuestionMatcher.search(query: "думаю профессии", questions: [q], grammarLessons: [lesson])
        XCTAssertEqual(result.matchedQuestions.map(\.id), ["ex-01"])
        XCTAssertEqual(result.matchedGrammarLessonIDs, ["g-case6"])
    }

    func testExamTopicDiagnosticsSortsWeakestTopicFirst() {
        let q1 = ExamQuestion(
            id: "q1", examType: "专四", paperLabelZh: "样卷", paperLabelRu: "Образец", year: 2024,
            topic: "cases", topicZh: "格", topicRu: "Падежи",
            promptRu: "Я вижу ___.", promptZh: "我看见___。",
            options: ["друг", "друга", "другу", "другом"], correctIndex: 1,
            explanationZh: "四格", explanationRu: "Вин. п.", keywords: ["видеть"]
        )
        let q2 = ExamQuestion(
            id: "q2", examType: "专八", paperLabelZh: "样卷", paperLabelRu: "Образец", year: 2024,
            topic: "aspect", topicZh: "体", topicRu: "Вид",
            promptRu: "Он ___ письмо.", promptZh: "他写完了信。",
            options: ["писал", "написал", "пишет", "напишет"], correctIndex: 1,
            explanationZh: "完成体", explanationRu: "Сов. вид", keywords: ["написать"]
        )
        let course = ExamCourse(version: 1, language: "ru", noticeZh: "", noticeRu: "", questions: [q1, q2])
        let m = ExamMistakeRecord(questionID: "q2", wrongCount: 2)
        let diag = course.topicDiagnostics(mistakes: [m])
        XCTAssertEqual(diag.first?.topic, "aspect")
        XCTAssertEqual(diag.first?.mistakeCount, 2)
    }

    func testExamPaperCatalogCoversGaokao2010To2026AndAllCategories() {
        let papers = ExamPaperCatalog.allPapers
        XCTAssertGreaterThanOrEqual(papers.count, 56)

        // Every year 2010...2026 has both National and Shanghai Gaokao archives
        for year in 2010...2026 {
            let yrPapers = ExamPaperCatalog.filter(category: .gaokao, year: year)
            XCTAssertTrue(yrPapers.contains(where: { $0.province == "全国卷" }), "Missing National Gaokao \(year)")
            XCTAssertTrue(yrPapers.contains(where: { $0.province == "上海市" }), "Missing Shanghai Gaokao \(year)")
        }

        // 2020 pandemic delay date is accurately marked
        let national2020 = papers.first(where: { $0.id == "gaokao-national-2020" })
        XCTAssertNotNil(national2020)
        XCTAssertTrue(national2020?.examDateText.contains("7月8日") == true)

        // Regional filter returns both Heilongjiang mock and National Gaokao applicable to Heilongjiang
        let hlj = ExamPaperCatalog.filter(province: "黑龙江省")
        XCTAssertTrue(hlj.contains(where: { $0.category == .provincialMock }))
        XCTAssertTrue(hlj.contains(where: { $0.category == .gaokao }))

        // SPbU TORFL A1-C2 official public demos all use HTTPS
        let torfl = ExamPaperCatalog.filter(category: .torfl)
        XCTAssertEqual(torfl.count, 6)
        XCTAssertTrue(torfl.allSatisfy { $0.officialPDFURL?.hasPrefix("https://") == true })
    }

    func testRussianStressAnnotatorPreservesCaseAndAnnotatesFromIndex() {
        let lex1 = Lexeme(id: "lx-privet", lemma: "привет", stress: "приве\u{0301}т", gloss: "你好", forms: nil, examples: nil, source: "test")
        let lex2 = Lexeme(id: "lx-moskva", lemma: "москва", stress: "москва\u{0301}", gloss: "莫斯科", forms: nil, examples: nil, source: "test")
        let index = OfflineLexiconIndex(entries: [lex1, lex2])
        let res = RussianStressAnnotator.annotate("Привет, МОСКВА!", using: index)
        XCTAssertEqual(res.totalRussianWords, 2)
        XCTAssertEqual(res.matchedWordCount, 2)
        XCTAssertEqual(res.annotatedWordCount, 2)
        XCTAssertTrue(res.annotatedText.contains("Приве\u{0301}т"))
        XCTAssertTrue(res.annotatedText.contains("МОСКВА\u{0301}"))
    }
}
