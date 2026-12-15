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
}
