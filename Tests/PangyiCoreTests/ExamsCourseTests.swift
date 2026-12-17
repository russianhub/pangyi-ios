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
        let m = ExamMistakeRecord(questionID: "q2", selectedIndex: 0)
        let diag = course.topicDiagnostics(mistakes: [m])
        XCTAssertEqual(diag.first?.topic, "aspect")
        XCTAssertEqual(diag.first?.mistakeCount, 1)
    }
}
