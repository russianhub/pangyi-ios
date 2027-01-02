import Foundation
import XCTest
@testable import PangyiCore

final class MorphologyCourseTests: XCTestCase {
    private func repoRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // PangyiCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    private func loadRealCourseData() throws -> Data {
        let url = repoRootURL()
            .appendingPathComponent("backend")
            .appendingPathComponent("data")
            .appendingPathComponent("morphology-course.json")
        return try Data(contentsOf: url)
    }

    private func loadRealCourse() throws -> MorphologyCourse {
        try MorphologyCourse.decode(from: try loadRealCourseData())
    }

    private func loadMorphologyCasesTSV() throws -> [[String: String]] {
        let url = repoRootURL()
            .appendingPathComponent("docs")
            .appendingPathComponent("morphology-cases.tsv")
        let content = try String(contentsOf: url, encoding: .utf8)
        let lines = content
            .split(whereSeparator: \.isNewline)
            .map { String($0) }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let headerLine = lines.first else {
            return []
        }
        let headers = headerLine.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        return lines.dropFirst().map { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            var dict: [String: String] = [:]
            for (index, key) in headers.enumerated() where index < fields.count {
                dict[key] = fields[index]
            }
            return dict
        }
    }

    private func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }
    }

    func testDecodeRealCourseAndCounts() throws {
        let course = try loadRealCourse()
        XCTAssertEqual(course.version, 1)
        XCTAssertEqual(course.language, "ru")
        XCTAssertEqual(course.paradigms.count, 18)
        XCTAssertEqual(course.paradigms.first?.id, "kniga")
        XCTAssertEqual(course.questions.count, 315)

        let stressCount = course.questions.filter { $0.kind == .stress }.count
        let formCount = course.questions.filter { $0.kind == .formOrGrammar }.count
        XCTAssertEqual(stressCount, 118)
        XCTAssertEqual(formCount, 197)
    }

    func testRussianModeHasZeroChineseOptionsAcrossAll30Questions() throws {
        let course = try loadRealCourse()
        XCTAssertEqual(course.questions.count, 315)

        let expectedExplicitRuIDs: Set<String> = [
            "mq-01", "mq-02", "mq-03", "mq-04", "mq-05",
            "mq-06", "mq-09", "mq-10", "mq-11", "mq-13"
        ]

        for question in course.questions {
            let ruOptions = question.localizedOptions(ru: true)
            XCTAssertEqual(ruOptions.count, 3, "Question \(question.id) must have 3 Russian options")
            XCTAssertEqual(Set(ruOptions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }).count, 3)

            for option in ruOptions {
                XCTAssertFalse(
                    containsCJK(option),
                    "Question \(question.id) leaked Chinese option in Russian mode: \(option)"
                )
            }

            if let correctRu = question.correctOption(ru: true) {
                XCTAssertFalse(containsCJK(correctRu), "Question \(question.id) correctOption(ru: true) leaked Chinese")
            } else {
                XCTFail("Missing correctOption(ru: true) for \(question.id)")
            }

            if expectedExplicitRuIDs.contains(question.id) {
                XCTAssertEqual(question.optionsRu?.count, question.options.count, "Expected optionsRu on \(question.id)")
            }
        }
    }

    func testStressDifferentiatedOptionsAreNotErroneouslyDeduplicated() throws {
        let course = try loadRealCourse()
        for id in ["mq-07", "mq-08", "mq-14", "mq-15", "mq-16", "mq-17"] {
            let question = try XCTUnwrap(course.question(withID: id))
            XCTAssertEqual(question.options.count, 3)
            XCTAssertEqual(Set(question.options).count, 3, "Stress-only differences in \(id) must stay distinct")
        }
    }

    func testAll15TSVCasesAreMappedWithProperQuestionKinds() throws {
        let course = try loadRealCourse()
        let rows = try loadMorphologyCasesTSV()
        XCTAssertEqual(rows.count, 300)

        let expectedIDs = Set(rows.compactMap { $0["id"] })
        XCTAssertEqual(expectedIDs.count, 300)

        let rowsByID = Dictionary(uniqueKeysWithValues: rows.compactMap { row -> (String, [String: String])? in
            guard let id = row["id"] else { return nil }
            return (id, row)
        })

        let mappedByCaseID = Dictionary(grouping: course.questions.filter { $0.sourceCaseID != nil }) {
            $0.sourceCaseID ?? ""
        }
        for caseID in expectedIDs {
            let qs = mappedByCaseID[caseID]
            XCTAssertNotNil(qs, "Missing question mapped to TSV row \(caseID)")
            guard let question = qs?.first, let row = rowsByID[caseID] else { continue }
            let answer = try XCTUnwrap(question.correctOption(ru: false), "Missing answer for TSV row \(caseID)")
            XCTAssertFalse(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if question.kind == .stress, let expectedStress = row["expected_stress"] {
                XCTAssertEqual(answer, expectedStress, "Stress answer mismatch for TSV row \(caseID)")
            } else if let expectedLemma = row["expected_lemma"] {
                let mentionsLemma = answer.contains(expectedLemma) || question.whyZh.contains(expectedLemma)
                XCTAssertTrue(mentionsLemma, "Grammar question for TSV row \(caseID) should reference lemma \(expectedLemma)")
            }
        }

        for homophoneID in ["03", "04", "05", "06"] {
            let qs = mappedByCaseID[homophoneID] ?? []
            XCTAssertFalse(qs.isEmpty)
            XCTAssertTrue(qs.allSatisfy { $0.kind == .formOrGrammar }, "Row \(homophoneID) should test formOrGrammar")
        }

        for stressID in ["07", "08", "14", "15"] {
            let qs = mappedByCaseID[stressID] ?? []
            XCTAssertFalse(qs.isEmpty)
            XCTAssertTrue(qs.allSatisfy { $0.kind == .stress }, "Row \(stressID) should test stress")
        }
    }

    func testParadigmTableCompletenessAndPerfectiveRule() throws {
        let course = try loadRealCourse()
        let nouns = course.paradigms.filter { $0.kind == .noun }
        let verbs = course.paradigms.filter { $0.kind == .verb }
        let adjectives = course.paradigms.filter { $0.kind == .adjective }
        XCTAssertEqual(nouns.count, 6)
        XCTAssertEqual(verbs.count, 10)
        XCTAssertEqual(adjectives.count, 2)

        for noun in nouns {
            XCTAssertNotNil(noun.animacyZh)
            XCTAssertNotNil(noun.animacyRu)
            let rows = noun.groups.flatMap(\.rows)
            XCTAssertEqual(rows.count, 6)
            XCTAssertEqual(rows.compactMap(\.caseNumber), [1, 2, 3, 4, 5, 6])
            XCTAssertTrue(rows.allSatisfy { !$0.primaryForm.isEmpty && !($0.secondaryForm ?? "").isEmpty })
        }

        for verb in verbs {
            XCTAssertNotNil(verb.aspectZh)
            XCTAssertNotNil(verb.aspectRu)
            XCTAssertEqual(verb.groups.count, 3)
            XCTAssertEqual(verb.groups[0].rows.count, 6)
            XCTAssertEqual(verb.groups[1].rows.count, 4)
            XCTAssertEqual(verb.groups[2].rows.count, 2)

            if verb.id == "sdelat" {
                XCTAssertNil(verb.compoundFutureNoteZh)
                XCTAssertTrue(verb.groups[0].titleZh.contains("将来"))
                XCTAssertTrue(verb.groups[0].titleRu.lowercased().contains("будущее"))
            } else {
                XCTAssertFalse((verb.compoundFutureNoteZh ?? "").isEmpty)
                XCTAssertFalse((verb.compoundFutureNoteRu ?? "").isEmpty)
            }
        }
    }

    func testHomographSearchReturnsBothZamokCandidates() throws {
        let course = try loadRealCourse()

        for query in ["замок", "ЗАМОК", "за\u{0301}мок", "замо\u{0301}к", "замка"] {
            let matches = course.searchParadigms(query: query)
            let zamokMatches = matches.filter { $0.lemma == "замок" }
            XCTAssertEqual(zamokMatches.count, 2, "Expected both замок paradigms for query '\(query)'")
            guard zamokMatches.count == 2 else { continue }
            XCTAssertNotEqual(zamokMatches[0].id, zamokMatches[1].id)
            XCTAssertNotEqual(zamokMatches[0].meaningZh, zamokMatches[1].meaningZh)
        }

        let castleMatches = course.searchParadigms(query: "城堡")
        XCTAssertEqual(castleMatches.map(\.id), ["zamok-castle"])

        let lockMatches = course.searchParadigms(query: "门锁")
        XCTAssertEqual(lockMatches.map(\.id), ["zamok-lock"])
    }

    func testYoPreservationAndAccentInsensitiveSearch() throws {
        let course = try loadRealCourse()
        let yolka = try XCTUnwrap(course.paradigm(withID: "yolka"))
        XCTAssertEqual(yolka.lemma, "ёлка")
        XCTAssertTrue(yolka.allForms.allSatisfy { $0.contains("ё") })
        XCTAssertTrue(MorphologyCourse.hasValidStressMarking(in: "ёлками"))

        let idti = try XCTUnwrap(course.paradigm(withID: "idti"))
        XCTAssertTrue(idti.allForms.contains("идёшь"))
        XCTAssertTrue(idti.allForms.contains("шёл"))

        XCTAssertTrue(course.searchParadigms(query: "ёлка").contains { $0.id == "yolka" })
        XCTAssertTrue(course.searchParadigms(query: "елка").contains { $0.id == "yolka" })
        XCTAssertTrue(course.searchParadigms(query: "книгами").contains { $0.id == "kniga" })
        XCTAssertTrue(course.searchParadigms(query: "КНИ\u{0301}ГАМИ").contains { $0.id == "kniga" })
        XCTAssertTrue(course.searchParadigms(query: "窗户").contains { $0.id == "okno" })
    }

    func testMalformedCourseDataIsRejected() throws {
        let validData = try loadRealCourseData()
        guard let jsonObject = try JSONSerialization.jsonObject(with: validData) as? [String: Any] else {
            XCTFail("Expected JSON object")
            return
        }

        XCTAssertThrowsError(try MorphologyCourse.decode(from: Data("{bad json".utf8)))

        var badVersion = jsonObject
        badVersion["version"] = 2
        let badVersionData = try JSONSerialization.data(withJSONObject: badVersion)
        XCTAssertThrowsError(try MorphologyCourse.decode(from: badVersionData))

        var badLanguage = jsonObject
        badLanguage["language"] = "en"
        let badLanguageData = try JSONSerialization.data(withJSONObject: badLanguage)
        XCTAssertThrowsError(try MorphologyCourse.decode(from: badLanguageData))

        var leakedStress = jsonObject
        if var questions = leakedStress["questions"] as? [[String: Any]],
           let stressIdx = questions.firstIndex(where: { ($0["kind"] as? String) == "stress" }) {
            questions[stressIdx]["context"] = "У окна\u{0301} стоит стол."
            leakedStress["questions"] = questions
            let leakedData = try JSONSerialization.data(withJSONObject: leakedStress)
            XCTAssertThrowsError(try MorphologyCourse.decode(from: leakedData))
        } else {
            XCTFail("Expected at least one stress question")
        }

        var dupOptions = jsonObject
        if var questions = dupOptions["questions"] as? [[String: Any]] {
            questions[0]["options"] = ["A", "A", "B"]
            dupOptions["questions"] = questions
            let dupOptionsData = try JSONSerialization.data(withJSONObject: dupOptions)
            XCTAssertThrowsError(try MorphologyCourse.decode(from: dupOptionsData))
        }

        var badOptionsRuLength = jsonObject
        if var questions = badOptionsRuLength["questions"] as? [[String: Any]] {
            questions[0]["optionsRu"] = ["Один", "Два"]
            badOptionsRuLength["questions"] = questions
            let data = try JSONSerialization.data(withJSONObject: badOptionsRuLength)
            XCTAssertThrowsError(try MorphologyCourse.decode(from: data))
        }

        var dupOptionsRu = jsonObject
        if var questions = dupOptionsRu["questions"] as? [[String: Any]] {
            questions[0]["optionsRu"] = ["Один", "Один", "Два"]
            dupOptionsRu["questions"] = questions
            let data = try JSONSerialization.data(withJSONObject: dupOptionsRu)
            XCTAssertThrowsError(try MorphologyCourse.decode(from: data))
        }

        var emptyOptionRu = jsonObject
        if var questions = emptyOptionRu["questions"] as? [[String: Any]] {
            questions[0]["optionsRu"] = ["Один", "   ", "Два"]
            emptyOptionRu["questions"] = questions
            let data = try JSONSerialization.data(withJSONObject: emptyOptionRu)
            XCTAssertThrowsError(try MorphologyCourse.decode(from: data))
        }

        var missingStress = jsonObject
        if var paradigms = missingStress["paradigms"] as? [[String: Any]] {
            paradigms[0]["stressedLemma"] = "книга"
            missingStress["paradigms"] = paradigms
            let missingStressData = try JSONSerialization.data(withJSONObject: missingStress)
            XCTAssertThrowsError(try MorphologyCourse.decode(from: missingStressData))
        }
    }

    func testPracticeRoundDuplicateGuardForbidSkipWrongRetryAndResume() throws {
        let course = try loadRealCourse()
        var round = MorphologyPracticeRound.makeRound(from: course, filter: .all, limit: 10, seed: 42)
        XCTAssertEqual(round.totalCount, 10)
        XCTAssertEqual(Set(round.questionIDs).count, 10)
        XCTAssertFalse(round.isCompleted)

        XCTAssertFalse(round.canAdvance)
        XCTAssertFalse(round.advance())
        XCTAssertEqual(round.currentIndex, 0)

        let q0 = try XCTUnwrap(round.currentQuestion(in: course))
        XCTAssertTrue(round.submitAnswer(q0.answerIndex, in: course))
        XCTAssertFalse(round.submitAnswer((q0.answerIndex + 1) % 3, in: course))
        XCTAssertEqual(round.answeredCount, 1)
        XCTAssertEqual(round.correctCount, 1)
        XCTAssertTrue(round.canAdvance)

        let resumedSnapshot = round
        XCTAssertEqual(resumedSnapshot.currentQuestionID, q0.id)
        XCTAssertEqual(resumedSnapshot.answersByQuestionID[q0.id]?.isCorrect, true)

        XCTAssertTrue(round.advance())
        for step in 1..<round.totalCount {
            let q = try XCTUnwrap(round.currentQuestion(in: course))
            let chosen = (step == 1 || step == 2) ? (q.answerIndex + 1) % 3 : q.answerIndex
            XCTAssertTrue(round.submitAnswer(chosen, in: course))
            XCTAssertTrue(round.advance())
        }

        XCTAssertTrue(round.isCompleted)
        XCTAssertEqual(round.correctCount, 8)
        XCTAssertEqual(round.wrongQuestionIDs.count, 2)

        var retryRound = try XCTUnwrap(round.makeWrongOnlyRetryRound())
        XCTAssertTrue(retryRound.isWrongOnlyRetry)
        XCTAssertEqual(retryRound.questionIDs, round.wrongQuestionIDs)

        for _ in 0..<retryRound.totalCount {
            let q = try XCTUnwrap(retryRound.currentQuestion(in: course))
            XCTAssertTrue(retryRound.submitAnswer(q.answerIndex, in: course))
            XCTAssertTrue(retryRound.advance())
        }
        XCTAssertTrue(retryRound.isCompleted)
        XCTAssertEqual(retryRound.correctCount, 2)
        XCTAssertNil(retryRound.makeWrongOnlyRetryRound())
    }

    func testPracticeRoundFilteringByQuestionKind() throws {
        let course = try loadRealCourse()
        let stressRound = MorphologyPracticeRound.makeRound(from: course, filter: .stress, limit: 10, seed: 7)
        XCTAssertEqual(stressRound.totalCount, 10)
        XCTAssertTrue(stressRound.questionIDs.allSatisfy { course.question(withID: $0)?.kind == .stress })

        let formRound = MorphologyPracticeRound.makeRound(from: course, filter: .formOrGrammar, limit: 10, seed: 7)
        XCTAssertEqual(formRound.totalCount, 10)
        XCTAssertTrue(formRound.questionIDs.allSatisfy { course.question(withID: $0)?.kind == .formOrGrammar })
    }

    func testMorphologyProgressStorePersistsParadigmAndKeepsZamokSensesSeparate() {
        let suiteName = "pangyi.morph.progress.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        MorphologyProgressStore.saveLastParadigmID("idti-directed", defaults: defaults)
        _ = MorphologyProgressStore.recordAnswer(
            questionID: "q-zamok-castle",
            isCorrect: false,
            isStress: true,
            stressTargetID: "zamok-castle",
            defaults: defaults
        )
        _ = MorphologyProgressStore.recordAnswer(
            questionID: "q-zamok-lock",
            isCorrect: false,
            isStress: true,
            stressTargetID: "zamok-lock",
            defaults: defaults
        )

        let snap = MorphologyProgressStore.load(defaults: defaults)
        XCTAssertEqual(snap.lastParadigmID, "idti-directed")
        XCTAssertEqual(snap.wrongStressItemIDs, Set(["zamok-castle", "zamok-lock"]))

        _ = MorphologyProgressStore.recordAnswer(
            questionID: "q-zamok-castle",
            isCorrect: true,
            isStress: true,
            stressTargetID: "zamok-castle",
            defaults: defaults
        )
        let afterFix = MorphologyProgressStore.load(defaults: defaults)
        XCTAssertEqual(afterFix.wrongStressItemIDs, Set(["zamok-lock"]))
    }

func testCaseDeclensionQuiz8QuestionsAndVerbMotionQuiz6Questions() throws {
        let suiteName = "pangyi.test.morph.quizzes.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/morphology-course.json"))
        let course = try MorphologyCourse.decode(from: data)

        // Preserve zamok-castle, zamok-lock, idti, and idti-directed
        let ids = Set(course.paradigms.map(\.id))
        XCTAssertTrue(ids.contains("zamok-castle"))
        XCTAssertTrue(ids.contains("zamok-lock"))
        XCTAssertTrue(ids.contains("idti"))
        XCTAssertTrue(ids.contains("idti-directed"))

        let caseQuestions = CaseDeclensionQuizBuilder.buildQuestions(from: course.paradigms, limit: 8)
        XCTAssertEqual(caseQuestions.count, 8)
        for q in caseQuestions {
            XCTAssertGreaterThanOrEqual(q.options.count, 2)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
        }
        _ = CaseDeclensionWrongStore.recordWrong(questionID: caseQuestions[0].id, defaults: defaults)
        XCTAssertEqual(CaseDeclensionWrongStore.load(defaults: defaults), [caseQuestions[0].id])

        let verbQuestions = VerbMotionQuizBuilder.buildQuestions(from: course.paradigms, limit: 6)
        XCTAssertEqual(verbQuestions.count, 6)
        for q in verbQuestions {
            XCTAssertEqual(q.options.count, 2)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
        }
        _ = VerbMotionWrongStore.recordWrong(questionID: verbQuestions[0].id, defaults: defaults)
        XCTAssertEqual(VerbMotionWrongStore.load(defaults: defaults), [verbQuestions[0].id])
    }

func testNumeralNounQuizBuilderReturnsEightValidQuestionsFromExistingParadigms() throws {
        let suiteName = "pangyi.test.morph.numeral.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/morphology-course.json"))
        let course = try MorphologyCourse.decode(from: data)

        let questions = NumeralNounQuizBuilder.buildQuestions(from: course.paradigms, limit: 8)
        XCTAssertEqual(questions.count, 8)
        for q in questions {
            XCTAssertGreaterThanOrEqual(q.options.count, 2)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
        }
        _ = NumeralNounWrongStore.recordWrong(questionID: questions[0].id, defaults: defaults)
        XCTAssertEqual(NumeralNounWrongStore.load(defaults: defaults), [questions[0].id])
    }

    func testSeededOptionShufflingBreaksCyclicIndexAndStaysStableAcrossPersistence() throws {
        let course = try loadRealCourse()
        let cyclicSubset = course.questions.filter { q in
            guard q.id.hasPrefix("mq-"), let n = Int(q.id.dropFirst(3)) else { return false }
            return n >= 31 && n <= 315
        }
        XCTAssertEqual(cyclicSubset.count, 285)

        let roundA = MorphologyPracticeRound(
            filter: .all,
            questionIDs: cyclicSubset.map(\.id),
            roundSeed: 20260401
        )
        let roundB = MorphologyPracticeRound(
            filter: .all,
            questionIDs: cyclicSubset.map(\.id),
            roundSeed: 99887766
        )

        // 1. Displayed correct positions under a seeded round must not follow a fixed mod-3 cycle
        let positionsA = cyclicSubset.compactMap { q in
            roundA.displayOptions(for: q, ru: false).firstIndex { $0.id == roundA.correctOptionID(for: q) }
        }
        let positionsB = cyclicSubset.compactMap { q in
            roundB.displayOptions(for: q, ru: false).firstIndex { $0.id == roundB.correctOptionID(for: q) }
        }
        XCTAssertEqual(positionsA.count, cyclicSubset.count)
        XCTAssertNotEqual(positionsA, positionsB, "Independent round seeds must produce independent option orders")
        let diffsFromCyclic = zip(cyclicSubset, positionsA).filter { $0.0.answerIndex != $0.1 }.count
        XCTAssertGreaterThan(diffsFromCyclic, 100, "Shuffled display positions must break raw cyclic answerIndex")

        // 2. Same roundSeed stays 100% stable across redraw and JSON persistence (rotation / background / resume)
        let encoded = try JSONEncoder().encode(roundA)
        let restored = try JSONDecoder().decode(MorphologyPracticeRound.self, from: encoded)
        XCTAssertEqual(restored.roundSeed, roundA.roundSeed)
        for q in cyclicSubset.prefix(20) {
            XCTAssertEqual(
                roundA.displayOptions(for: q, ru: false),
                restored.displayOptions(for: q, ru: false),
                "Option order for \(q.id) must stay identical after persistence restore"
            )
        }

        // 3. Grading strictly by stable option ID matches correct option text & aligns wrong-answer retry
        var liveRound = MorphologyPracticeRound(
            filter: .all,
            questionIDs: Array(cyclicSubset.prefix(3).map(\.id)),
            roundSeed: 424242
        )
        let q0 = try XCTUnwrap(liveRound.currentQuestion(in: course))
        let opts0 = liveRound.displayOptions(for: q0, ru: false)
        let wrongOpt0 = try XCTUnwrap(opts0.first { $0.id != liveRound.correctOptionID(for: q0) })
        XCTAssertTrue(liveRound.submitOption(id: wrongOpt0.id, in: course))
        XCTAssertEqual(liveRound.answersByQuestionID[q0.id]?.isCorrect, false)
        XCTAssertEqual(liveRound.answersByQuestionID[q0.id]?.selectedOptionID, wrongOpt0.id)
        XCTAssertTrue(liveRound.advance())

        let q1 = try XCTUnwrap(liveRound.currentQuestion(in: course))
        let correctID1 = liveRound.correctOptionID(for: q1)
        XCTAssertTrue(liveRound.submitOption(id: correctID1, in: course))
        XCTAssertEqual(liveRound.answersByQuestionID[q1.id]?.isCorrect, true)
        XCTAssertEqual(liveRound.answersByQuestionID[q1.id]?.selectedIndex, q1.answerIndex)

        let retryRound = try XCTUnwrap(liveRound.makeWrongOnlyRetryRound())
        XCTAssertEqual(retryRound.questionIDs, [q0.id])
        XCTAssertNotEqual(retryRound.roundSeed, liveRound.roundSeed)
    }


    func testSwitchFromNormalToWrongOnlyRoundPersistsBeforeFirstAnswerAndRestoresExactOrder() throws {
        let course = try loadRealCourse()
        let suiteName = "pangyi.test.morphology.wrongonly.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sampleIDs = Array(course.questions.prefix(6).map(\.id))
        var normalRound = MorphologyPracticeRound(
            filter: .all,
            questionIDs: sampleIDs,
            isWrongOnlyRetry: false,
            roundSeed: 100200300
        )
        MorphologyProgressStore.saveActiveRound(normalRound, defaults: defaults)

        // Answer first two questions wrong in the normal round
        let q0 = try XCTUnwrap(normalRound.currentQuestion(in: course))
        let wrong0 = try XCTUnwrap(normalRound.displayOptions(for: q0, ru: false).first { $0.id != normalRound.correctOptionID(for: q0) })
        XCTAssertTrue(normalRound.submitOption(id: wrong0.id, in: course))
        XCTAssertTrue(normalRound.advance())

        let q1 = try XCTUnwrap(normalRound.currentQuestion(in: course))
        let wrong1 = try XCTUnwrap(normalRound.displayOptions(for: q1, ru: false).first { $0.id != normalRound.correctOptionID(for: q1) })
        XCTAssertTrue(normalRound.submitOption(id: wrong1.id, in: course))

        // Switch from normal round to wrong-only round and IMMEDIATELY persist before answering any question
        let wrongOnlyRound = MorphologyPracticeRound(
            filter: .all,
            questionIDs: [q0.id, q1.id],
            isWrongOnlyRetry: true,
            roundSeed: 998877665
        )
        XCTAssertTrue(wrongOnlyRound.answersByQuestionID.isEmpty, "Must persist BEFORE first answer is submitted")
        let expectedOpts0 = wrongOnlyRound.displayOptions(for: q0, ru: false)
        let expectedOpts1 = wrongOnlyRound.displayOptions(for: q1, ru: false)
        MorphologyProgressStore.saveActiveRound(wrongOnlyRound, defaults: defaults)

        // Simulate immediate exit and re-entry from disk
        let restored = try XCTUnwrap(MorphologyProgressStore.loadActiveRound(defaults: defaults))
        XCTAssertTrue(restored.isWrongOnlyRetry, "Restored round must preserve wrong-only flag")
        XCTAssertEqual(restored.questionIDs, [q0.id, q1.id], "Restored round must preserve wrong-only question IDs")
        XCTAssertEqual(restored.roundSeed, wrongOnlyRound.roundSeed, "Restored round must preserve exact roundSeed")
        XCTAssertTrue(restored.answersByQuestionID.isEmpty)
        XCTAssertEqual(restored.displayOptions(for: q0, ru: false), expectedOpts0)
        XCTAssertEqual(restored.displayOptions(for: q1, ru: false), expectedOpts1)
    }
}
