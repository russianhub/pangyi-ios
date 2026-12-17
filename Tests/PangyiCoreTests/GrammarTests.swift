import XCTest
@testable import PangyiCore

final class GrammarTests: XCTestCase {
    private func loadGrammarJSONData() throws -> Data {
        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let candidate = directory.appendingPathComponent("backend/data/grammar.json")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return try Data(contentsOf: candidate)
            }
            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path {
                break
            }
            directory = parent
        }
        throw NSError(
            domain: "GrammarTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Unable to locate backend/data/grammar.json"]
        )
    }

    private func loadCourse() throws -> GrammarCourse {
        let data = try loadGrammarJSONData()
        return try GrammarCourse.decode(from: data)
    }

    func testDecodeRealDatasetHas17Lessons51Examples68Questions() throws {
        let course = try loadCourse()
        XCTAssertEqual(course.version, 1)
        XCTAssertEqual(course.language, "ru")
        XCTAssertEqual(course.lessons.count, 17)
        XCTAssertEqual(course.lessons.first?.id, "noun-gender")

        let totalExamples = course.lessons.reduce(0) { $0 + $1.examples.count }
        let totalQuestions = course.lessons.reduce(0) { $0 + $1.questions.count }
        XCTAssertEqual(totalExamples, 51)
        XCTAssertEqual(totalQuestions, 68)

        for lesson in course.lessons {
            XCTAssertEqual(lesson.examples.count, 3, "Lesson \(lesson.id) should have 3 examples")
            XCTAssertEqual(lesson.questions.count, 4, "Lesson \(lesson.id) should have 4 questions")
            for question in lesson.questions {
                XCTAssertEqual(question.options.count, 3)
                XCTAssertEqual(Set(question.options).count, 3)
                XCTAssertTrue((0..<3).contains(question.answerIndex))
            }
        }
    }

    func testLessonOrderAndGroupsMatchSpecification() throws {
        let course = try loadCourse()
        let sections = course.groupedLessons()
        XCTAssertEqual(sections.map(\.group), [.basics, .cases, .verbs])
        XCTAssertEqual(sections[0].lessons.count, 5)
        XCTAssertEqual(sections[1].lessons.count, 7)
        XCTAssertEqual(sections[2].lessons.count, 5)
        XCTAssertEqual(
            Array(course.lessons.prefix(3).map(\.id)),
            ["noun-gender", "noun-plural", "adjective-agreement"]
        )
    }

    func testDecodeRejectsCorruptedAndInvalidData() throws {
        XCTAssertThrowsError(try GrammarCourse.decode(from: Data()))
        XCTAssertThrowsError(try GrammarCourse.decode(from: Data("{broken".utf8)))

        let zeroVersion = #"{"version":0,"language":"ru","lessons":[]}"#
        XCTAssertThrowsError(try GrammarCourse.decode(from: Data(zeroVersion.utf8))) { error in
            XCTAssertEqual(error as? GrammarDecodeError, .invalidVersion(0))
        }

        let emptyLessons = #"{"version":1,"language":"ru","lessons":[]}"#
        XCTAssertThrowsError(try GrammarCourse.decode(from: Data(emptyLessons.utf8))) { error in
            XCTAssertEqual(error as? GrammarDecodeError, .emptyLessons)
        }

        let validExample = GrammarExample(ru: "Э́то дом.", zh: "这是房子。")
        let badOptionCountQuestion = GrammarQuestion(
            id: "q-bad-count",
            promptZh: "选词",
            promptRu: "Выберите",
            options: ["один", "два"],
            answerIndex: 0,
            whyZh: "解析",
            whyRu: "Объяснение"
        )
        let badCountCourse = GrammarCourse(
            version: 1,
            language: "ru",
            lessons: [
                GrammarLesson(
                    id: "l1",
                    titleZh: "课",
                    titleRu: "Урок",
                    ruleZh: "规则",
                    ruleRu: "Правило",
                    examples: [validExample],
                    questions: [badOptionCountQuestion]
                )
            ]
        )
        let badCountData = try JSONEncoder().encode(badCountCourse)
        XCTAssertThrowsError(try GrammarCourse.decode(from: badCountData)) { error in
            XCTAssertEqual(error as? GrammarDecodeError, .invalidOptionCount(questionID: "q-bad-count", count: 2))
        }

        let dupOptionsQuestion = GrammarQuestion(
            id: "q-dup-opt",
            promptZh: "选词",
            promptRu: "Выберите",
            options: ["дом", "дом", "окно"],
            answerIndex: 0,
            whyZh: "解析",
            whyRu: "Объяснение"
        )
        let dupOptCourse = GrammarCourse(
            version: 1,
            language: "ru",
            lessons: [
                GrammarLesson(
                    id: "l1",
                    titleZh: "课",
                    titleRu: "Урок",
                    ruleZh: "规则",
                    ruleRu: "Правило",
                    examples: [validExample],
                    questions: [dupOptionsQuestion]
                )
            ]
        )
        let dupOptData = try JSONEncoder().encode(dupOptCourse)
        XCTAssertThrowsError(try GrammarCourse.decode(from: dupOptData)) { error in
            XCTAssertEqual(error as? GrammarDecodeError, .duplicateOptions(questionID: "q-dup-opt"))
        }

        let oobQuestion = GrammarQuestion(
            id: "q-oob",
            promptZh: "选词",
            promptRu: "Выберите",
            options: ["один", "два", "три"],
            answerIndex: 3,
            whyZh: "解析",
            whyRu: "Объяснение"
        )
        let oobCourse = GrammarCourse(
            version: 1,
            language: "ru",
            lessons: [
                GrammarLesson(
                    id: "l1",
                    titleZh: "课",
                    titleRu: "Урок",
                    ruleZh: "规则",
                    ruleRu: "Правило",
                    examples: [validExample],
                    questions: [oobQuestion]
                )
            ]
        )
        let oobData = try JSONEncoder().encode(oobCourse)
        XCTAssertThrowsError(try GrammarCourse.decode(from: oobData)) { error in
            XCTAssertEqual(
                error as? GrammarDecodeError,
                .answerIndexOutOfBounds(questionID: "q-oob", answerIndex: 3, optionCount: 3)
            )
        }
    }

    func testSearchMatchesBilingualTitlesRulesAndExamplesIgnoringCaseAndStress() throws {
        let course = try loadCourse()

        // Matches stressed example word without accent mark and with uppercase input
        let appleMatches = course.searchLessons(query: "ЯБЛОКО")
        XCTAssertTrue(appleMatches.contains(where: { $0.id == "noun-gender" }))

        // Matches stressed rule/example word without combining acute accent
        let dormMatches = course.searchLessons(query: "общежитии")
        XCTAssertTrue(dormMatches.contains(where: { $0.id == "case-6-prepositional" }))

        // Matches Chinese title/rule terminology
        let accusativeMatches = course.searchLessons(query: "有生命")
        XCTAssertTrue(accusativeMatches.contains(where: { $0.id == "case-4-accusative" }))

        // Matches Russian title ignoring case
        let aspectMatches = course.searchLessons(query: "виды глагола")
        XCTAssertEqual(aspectMatches.map(\.id), ["verb-aspect"])
    }

    func testSearchReturnsEmptyForUnmatchedQueryAndAllForWhitespace() throws {
        let course = try loadCourse()
        XCTAssertTrue(course.searchLessons(query: "不存在的语法关键词xyz").isEmpty)
        XCTAssertTrue(course.groupedLessons(matching: "不存在的语法关键词xyz").isEmpty)
        XCTAssertEqual(course.searchLessons(query: "   \n ").count, 17)
    }

    func testDuplicateAnswerSubmissionDoesNotDoubleScore() throws {
        let course = try loadCourse()
        let firstLesson = try XCTUnwrap(course.lessons.first)
        let firstQuestion = try XCTUnwrap(firstLesson.questions.first)
        var state = GrammarCourseProgressState()

        let wrongIndex = (firstQuestion.answerIndex + 1) % 3
        let firstOutcome = state.submitAnswer(for: firstLesson, optionIndex: wrongIndex)
        let secondOutcome = state.submitAnswer(for: firstLesson, optionIndex: firstQuestion.answerIndex)

        XCTAssertEqual(firstOutcome?.isCorrect, false)
        XCTAssertEqual(secondOutcome?.selectedIndex, wrongIndex, "Duplicate tap must not overwrite existing answer")
        XCTAssertEqual(state.attempt(for: firstLesson).answeredCount, 1)
        XCTAssertEqual(state.attempt(for: firstLesson).correctCount, 0)
    }

    func testLessonCompletionRequiresAnsweringAllQuestions() throws {
        let course = try loadCourse()
        let lesson = try XCTUnwrap(course.lessons.first)
        var state = GrammarCourseProgressState()

        for index in 0..<(lesson.questions.count - 1) {
            let question = lesson.questions[index]
            _ = state.submitAnswer(for: lesson, optionIndex: question.answerIndex)
            state.advance(for: lesson)
            XCTAssertFalse(
                state.progress(for: lesson.id).isCompleted(in: lesson),
                "Lesson must not be marked completed before all questions are answered"
            )
        }

        let lastQuestion = try XCTUnwrap(lesson.questions.last)
        _ = state.submitAnswer(for: lesson, optionIndex: lastQuestion.answerIndex)
        state.advance(for: lesson)

        XCTAssertTrue(state.progress(for: lesson.id).isCompleted(in: lesson))
        XCTAssertEqual(state.completedLessonCount(in: course), 1)
    }

    func testRetryWrongOnlyTargetsMissedQuestionsAndUpdatesProgress() throws {
        let course = try loadCourse()
        let lesson = try XCTUnwrap(course.lessons.first)
        var state = GrammarCourseProgressState()

        // Answer first 2 wrong, last 2 right
        for (idx, question) in lesson.questions.enumerated() {
            let choice = idx < 2 ? (question.answerIndex + 1) % 3 : question.answerIndex
            _ = state.submitAnswer(for: lesson, optionIndex: choice)
            state.advance(for: lesson)
        }

        XCTAssertEqual(state.attempt(for: lesson).accuracyPercentage, 50)
        XCTAssertEqual(state.attempt(for: lesson).wrongQuestions.count, 2)

        let retry = state.startRetryWrong(for: lesson)
        XCTAssertTrue(retry.isRetryWrongOnly)
        XCTAssertEqual(retry.questions.count, 2)
        XCTAssertEqual(retry.questions.map(\.id), Array(lesson.questions.prefix(2).map(\.id)))

        // Answer both missed questions correctly on retry
        for question in retry.questions {
            _ = state.submitAnswer(for: lesson, optionIndex: question.answerIndex)
            state.advance(for: lesson)
        }

        XCTAssertTrue(state.attempt(for: lesson).isFinished)
        XCTAssertEqual(state.attempt(for: lesson).accuracyPercentage, 100)
        XCTAssertTrue(state.progress(for: lesson.id).wrongQuestions(in: lesson).isEmpty)
        XCTAssertEqual(state.progress(for: lesson.id).accuracyPercentage(in: lesson), 100)
    }

    func testCrossLessonProgressIsolationAndContinueLearning() throws {
        let course = try loadCourse()
        let lesson1 = course.lessons[0]
        let lesson2 = course.lessons[1]
        var state = GrammarCourseProgressState()

        // Complete lesson 1
        for question in lesson1.questions {
            _ = state.submitAnswer(for: lesson1, optionIndex: question.answerIndex)
            state.advance(for: lesson1)
        }

        // Answer 1 question in lesson 2
        _ = state.submitAnswer(for: lesson2, optionIndex: lesson2.questions[0].answerIndex)

        XCTAssertTrue(state.progress(for: lesson1.id).isCompleted(in: lesson1))
        XCTAssertFalse(state.progress(for: lesson2.id).isCompleted(in: lesson2))
        XCTAssertEqual(state.progress(for: lesson2.id).answeredCount(in: lesson2), 1)
        XCTAssertEqual(state.progress(for: course.lessons[2].id).answeredCount(in: course.lessons[2]), 0)
        XCTAssertEqual(state.continueLearningLesson(in: course)?.id, lesson2.id)
    }

    func testUnansweredQuestionCannotBeSkipped() throws {
        let lesson = try XCTUnwrap(loadCourse().lessons.first)
        var state = GrammarCourseProgressState()
        state.ensureAttempt(for: lesson)
        state.advance(for: lesson)
        XCTAssertEqual(state.attempt(for: lesson).currentQuestion?.id, lesson.questions.first?.id)
    }

    func testOutOfBoundsOptionIndexIsSafelyIgnored() throws {
        let course = try loadCourse()
        let lesson = try XCTUnwrap(course.lessons.first)
        var state = GrammarCourseProgressState()

        XCTAssertNil(state.submitAnswer(for: lesson, optionIndex: -1))
        XCTAssertNil(state.submitAnswer(for: lesson, optionIndex: 3))
        XCTAssertEqual(state.attempt(for: lesson).answeredCount, 0)
    }

    func testLocalKnowledgeIndexerFindsGrammarMorphologyAndExams() throws {
        let course = try loadCourse()
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let morphData = try Data(contentsOf: root.appendingPathComponent("backend/data/morphology-course.json"))
        let morph = try MorphologyCourse.decode(from: morphData)
        let examsData = try Data(contentsOf: root.appendingPathComponent("backend/data/exams-course.json"))
        let exams = try ExamCourse.decode(from: examsData)

        let hits = LocalKnowledgeIndexer.search(
            query: "格",
            grammar: course.lessons,
            paradigms: morph.paradigms,
            exams: exams.questions,
            ru: false
        )
        XCTAssertTrue(hits.contains(where: { $0.kind == .grammar }))
        XCTAssertTrue(hits.contains(where: { $0.kind == .exam }))
        XCTAssertTrue(LocalKnowledgeIndexer.search(query: "   ", grammar: course.lessons, paradigms: morph.paradigms, exams: exams.questions).isEmpty)
    }

    func testGrammarProgressPersistsSelectedAnswersCorrectnessAndLastLessonAcrossLaunches() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/grammar.json"))
        let course = try GrammarCourse.decode(from: data)
        let lesson = try XCTUnwrap(course.lessons.first)
        XCTAssertGreaterThanOrEqual(lesson.questions.count, 2)

        let suiteName = "pangyi.grammar.persist.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var state = GrammarCourseProgressState()
        let q1 = lesson.questions[0]
        let q2 = lesson.questions[1]
        let wrongIdx = (q2.answerIndex + 1) % q2.options.count

        _ = state.submitAnswer(for: lesson, optionIndex: q1.answerIndex)
        state.advance(for: lesson)
        _ = state.submitAnswer(for: lesson, optionIndex: wrongIdx)
        state.save(to: defaults)

        let reloaded = GrammarCourseProgressState.load(from: defaults)
        XCTAssertEqual(reloaded.lastVisitedLessonID, lesson.id)
        let prog = reloaded.progress(for: lesson.id)
        XCTAssertEqual(prog.selectedIndexByQuestionID[q1.id], q1.answerIndex)
        XCTAssertEqual(prog.latestCorrectnessByQuestionID[q1.id], true)
        XCTAssertEqual(prog.selectedIndexByQuestionID[q2.id], wrongIdx)
        XCTAssertEqual(prog.latestCorrectnessByQuestionID[q2.id], false)
    }

func testPrepositionCaseQuizBuilderReturnsEightValidQuestions() throws {
        let suiteName = "pangyi.test.grammar.prepquiz.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/grammar.json"))
        let course = try GrammarCourse.decode(from: data)
        XCTAssertEqual(course.lessons.count, 17)

        let questions = PrepositionCaseQuizBuilder.buildQuestions(from: course.lessons, limit: 8)
        XCTAssertEqual(questions.count, 8)
        for q in questions {
            XCTAssertGreaterThanOrEqual(q.options.count, 2)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
        }
        _ = PrepositionCaseWrongStore.recordWrong(questionID: questions[0].id, defaults: defaults)
        XCTAssertEqual(PrepositionCaseWrongStore.load(defaults: defaults), [questions[0].id])
    }

func testAdjectiveGenderQuizBuilderReturnsEightValidQuestions() throws {
        let suiteName = "pangyi.test.grammar.adjgender.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/grammar.json"))
        let course = try GrammarCourse.decode(from: data)
        XCTAssertEqual(course.lessons.count, 17)

        let questions = AdjectiveGenderQuizBuilder.buildQuestions(from: course.lessons, limit: 8)
        XCTAssertEqual(questions.count, 8)
        for q in questions {
            XCTAssertGreaterThanOrEqual(q.options.count, 2)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
        }
        _ = AdjectiveGenderWrongStore.recordWrong(questionID: questions[0].id, defaults: defaults)
        XCTAssertEqual(AdjectiveGenderWrongStore.load(defaults: defaults), [questions[0].id])
    }

    func testGrammarMasteryByGroupSummarizesAllGroups() {
        let q1 = GrammarQuestion(id: "q1", promptZh: "题1", promptRu: "В1", options: ["a", "b", "c"], answerIndex: 0, explanationZh: "解", explanationRu: "О")
        let lesson = GrammarLesson(
            id: "l1", group: .basics, titleZh: "入门", titleRu: "Основы",
            summaryZh: "摘要", summaryRu: "Кратко", keyRuleZh: "规则", keyRuleRu: "Правило",
            examples: [GrammarExample(ru: "Дом.", zh: "房子。")],
            questions: [q1]
        )
        let course = GrammarCourse(version: 1, language: "ru", lessons: [lesson])
        var state = GrammarCourseProgressState()
        let before = state.masteryByGroup(for: course).first { $0.group == .basics }
        XCTAssertEqual(before?.completedLessons, 0)
        XCTAssertEqual(before?.nextRecommendedLessonID, "l1")

        _ = state.submitAnswer(for: lesson, optionIndex: 0)
        let after = state.masteryByGroup(for: course).first { $0.group == .basics }
        XCTAssertEqual(after?.completedLessons, 1)
        XCTAssertNil(after?.nextRecommendedLessonID)
    }
}
