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
        let index = OfflineLexiconIndex()
        let res = RussianStressAnnotator.annotate("Здравствуйте, спасибо! РОССИЯ", using: index)
        XCTAssertEqual(res.totalRussianWords, 3)
        XCTAssertEqual(res.matchedWordCount, 3)
        XCTAssertEqual(res.annotatedWordCount, 3)
        XCTAssertTrue(res.annotatedText.contains("Здра\u{0301}вствуйте"))
        XCTAssertTrue(res.annotatedText.contains("спаси\u{0301}бо"))
        XCTAssertTrue(res.annotatedText.contains("РОССИ\u{0301}Я"))
    }

    func testRussianTypingCurriculumStagesFingersAndTiers() {
        XCTAssertEqual(RussianTypingCurriculum.stages.count, 5)
        XCTAssertTrue(RussianTypingCurriculum.stages.allSatisfy { !$0.prompts.isEmpty })
        XCTAssertEqual(RussianTypingCurriculum.finger(for: "ф"), .leftPinky)
        XCTAssertEqual(RussianTypingCurriculum.finger(for: "а"), .leftIndex)
        XCTAssertEqual(RussianTypingCurriculum.finger(for: "о"), .rightIndex)
        XCTAssertEqual(RussianTypingCurriculum.finger(for: " "), .thumb)
        XCTAssertEqual(RussianTypingCurriculum.nextExpectedKey(target: "привет", typed: "при"), "в")
        XCTAssertNil(RussianTypingCurriculum.nextExpectedKey(target: "привет", typed: "привет"))
        XCTAssertEqual(RussianTypingCurriculum.tier(forCPM: 150).wpm, 30)
    }

    func testBilingualReadingLibraryCoversA1ToB2AndAnnotatesOffline() {
        XCTAssertEqual(BilingualReadingLibrary.allArticles.count, 8)
        for level in BilingualReadingLevel.allCases {
            XCTAssertEqual(BilingualReadingLibrary.articles(for: level).count, 2)
        }
        let index = OfflineLexiconIndex()
        for article in BilingualReadingLibrary.allArticles {
            XCTAssertGreaterThanOrEqual(article.sentences.count, 5)
            XCTAssertGreaterThanOrEqual(article.keyVocab.count, 4)
            XCTAssertTrue(article.quiz.options.indices.contains(article.quiz.correctIndex))
            let annotated = RussianStressAnnotator.annotate(article.fullRussianText, using: index)
            XCTAssertGreaterThan(annotated.totalRussianWords, 20)
        }
    }

    func testRussianInflectionDrillEngineCoversAllFourCategories() {
        XCTAssertEqual(RussianInflectionDrillEngine.allDrills.count, 32)
        for cat in InflectionDrillCategory.allCases {
            let items = RussianInflectionDrillEngine.drills(for: cat)
            XCTAssertEqual(items.count, 8)
            XCTAssertTrue(items.allSatisfy { $0.options.indices.contains($0.correctIndex) })
        }
    }

    func testSpeakingRoleplayLibraryCoversSixOfflineScenarios() {
        XCTAssertEqual(SpeakingRoleplayLibrary.allScenarios.count, 6)
        for scenario in SpeakingRoleplayLibrary.allScenarios {
            XCTAssertGreaterThanOrEqual(scenario.turns.count, 5)
            XCTAssertTrue(scenario.turns.contains(where: { $0.isUserTurn }))
            XCTAssertTrue(scenario.turns.allSatisfy { !$0.russianStressed.isEmpty && !$0.chinese.isEmpty })
        }
    }

    func testAlphabetMilestoneMapCoversAll33LettersUniquely() {
        XCTAssertEqual(AlphabetMilestoneMap.stages.count, 5)
        let flat = AlphabetMilestoneMap.stages.flatMap(\.letters)
        XCTAssertEqual(flat.count, 33)
        XCTAssertEqual(AlphabetMilestoneMap.allCoveredLetters.count, 33)
        let stage1 = AlphabetMilestoneMap.stages[0]
        XCTAssertEqual(AlphabetMilestoneMap.masteredCount(in: stage1, masteredUppercases: ["А", "Я"]), 2)
    }

    func testRussianSpeechScoringEngineEvaluatesExactCloseAndMissedWords() {
        let exact = RussianSpeechScoringEngine.evaluate(
            targetStressed: "Здра́вствуйте! Вот мой па́спорт и биле́т.",
            spokenTranscript: "Здравствуйте вот мой паспорт и билет"
        )
        XCTAssertEqual(exact.scorePercent, 100)
        XCTAssertEqual(exact.starRating, 5)
        XCTAssertEqual(exact.matchedWordCount, 6)

        let partial = RussianSpeechScoringEngine.evaluate(
            targetStressed: "Чёрный чай с лимо́ном, без са́хара.",
            spokenTranscript: "черный чай с лимонам"
        )
        XCTAssertGreaterThanOrEqual(partial.scorePercent, 55)
        XCTAssertLessThan(partial.scorePercent, 100)
        XCTAssertTrue(partial.wordEvaluations.contains(where: { $0.status == .close }))
        XCTAssertTrue(partial.wordEvaluations.contains(where: { $0.status == .missed }))
    }

    func testRussianGrammarCheatSheetSearchAndRecommendation() {
        XCTAssertGreaterThanOrEqual(RussianGrammarCheatSheet.cards.count, 12)
        for cat in GrammarCheatCategory.allCases {
            XCTAssertFalse(
                RussianGrammarCheatSheet.filteredCards(category: cat).isEmpty,
                "Category \(cat.rawValue) should contain cards"
            )
        }

        let prepHits = RussianGrammarCheatSheet.filteredCards(query: "благодаря")
        XCTAssertTrue(prepHits.contains { $0.category == .prepositions })

        let caseHits = RussianGrammarCheatSheet.filteredCards(query: "四格")
        XCTAssertTrue(caseHits.contains { $0.id == "noun-accusative" })

        XCTAssertEqual(RussianGrammarCheatSheet.recommendedCategory(for: "运动动词 идти/ходить 辨析"), .motionVerbs)
        XCTAssertEqual(RussianGrammarCheatSheet.recommendedCategory(for: "前置词 в/на 方向与位置"), .prepositions)
        XCTAssertEqual(RussianGrammarCheatSheet.recommendedCategory(for: "完成体动词将来时"), .verbConjugation)
        XCTAssertEqual(RussianGrammarCheatSheet.recommendedCategory(for: "主动形动词后缀"), .participles)
        XCTAssertEqual(RussianGrammarCheatSheet.recommendedCategory(for: "形容词阴性四格变化"), .adjectives)
        XCTAssertEqual(RussianGrammarCheatSheet.recommendedCategory(for: "名词复数第二格"), .nounCases)
    }

    func testDailyStudySpotlightRotationAndAccentStripping() {
        XCTAssertGreaterThanOrEqual(DailyStudySpotlight.words.count, 20)
        let first = DailyStudySpotlight.wordOfDay(offset: 0)
        let next = DailyStudySpotlight.wordOfDay(offset: 1)
        XCTAssertNotEqual(first.id, next.id)
        XCTAssertFalse(first.plainRussian.contains("\u{0301}"))
        XCTAssertFalse(first.plainExample.contains("\u{0301}"))
        XCTAssertFalse(first.memoryTipZh.isEmpty)

        // Wrap-around with negative offset
        let prev = DailyStudySpotlight.wordOfDay(offset: -1)
        XCTAssertNotEqual(first.id, prev.id)
    }

    func testEbbinghausReviewEngineAndAppPreferences() {
        XCTAssertEqual(EbbinghausReviewEngine.forgettingCurveWithoutReview.count, 7)
        XCTAssertEqual(EbbinghausReviewEngine.retentionCurveWithReview.count, 7)
        XCTAssertGreaterThanOrEqual(EbbinghausReviewEngine.starterDecks.count, 3)

        let snapEmpty = EbbinghausReviewEngine.buildSnapshot(
            allItems: [],
            dueItems: [],
            reviewedTodayCount: 5,
            streakDays: 3,
            dailyGoalCount: 15
        )
        XCTAssertEqual(snapEmpty.dueCount, 0)
        XCTAssertEqual(snapEmpty.reviewedTodayCount, 5)
        XCTAssertGreaterThanOrEqual(snapEmpty.recommendedCount, 6)
        XCTAssertEqual(snapEmpty.streakDays, 3)

        let blitz = EbbinghausReviewEngine.buildBlitzQuestions(from: [], count: 8)
        XCTAssertEqual(blitz.count, 8)
        XCTAssertTrue(blitz.allSatisfy { $0.options.count == 4 && $0.options.contains($0.correctOption) })

        let suite = UserDefaults(suiteName: "PangyiPrefsTest-\(UUID().uuidString)")!
        var prefs = AppPreferences.default
        prefs.theme = .dark
        prefs.speechRate = 0.80
        prefs.dailyReviewGoal = 25
        prefs.ebbinghausIntensity = .sprint
        AppPreferencesStore.save(prefs, defaults: suite)
        let loaded = AppPreferencesStore.load(defaults: suite)
        XCTAssertEqual(loaded.theme, .dark)
        XCTAssertEqual(loaded.speechRate, 0.80, accuracy: 0.001)
        XCTAssertEqual(loaded.dailyReviewGoal, 25)
        XCTAssertEqual(loaded.ebbinghausIntensity, .sprint)
    }

    func testExamLocalPDFStoreSanitizesTraversalAndValidatesPDFHeader() throws {
        XCTAssertFalse(ExamLocalPDFStore.sanitizedPaperID("../../etc/passwd").contains(".."))
        XCTAssertFalse(ExamLocalPDFStore.sanitizedPaperID("../../etc/passwd").contains("/"))
        XCTAssertFalse(ExamLocalPDFStore.sanitizedPaperID("foo\\bar/../baz").contains("\\"))
        XCTAssertEqual(ExamLocalPDFStore.sanitizedPaperID("..."), "paper")
        XCTAssertEqual(ExamLocalPDFStore.sanitizedPaperID("gaokao-2025_ru"), "gaokao-2025_ru")

        let tmpDir = FileManager.default.temporaryDirectory
        let badFile = tmpDir.appendingPathComponent("pangyi-bad-\(UUID().uuidString).pdf")
        let goodFile = tmpDir.appendingPathComponent("pangyi-good-\(UUID().uuidString).pdf")
        let testPaperID = "unit-test-pdf-\(UUID().uuidString)"
        defer {
            try? FileManager.default.removeItem(at: badFile)
            try? FileManager.default.removeItem(at: goodFile)
            ExamLocalPDFStore.removePDF(for: testPaperID)
        }

        try Data("<html>not a pdf</html>".utf8).write(to: badFile)
        XCTAssertThrowsError(try ExamLocalPDFStore.savePDF(from: badFile, for: testPaperID)) { error in
            XCTAssertEqual(error as? ExamLocalPDFError, .invalidPDFHeader)
        }

        try Data("%PDF-1.4\n%test\n".utf8).write(to: goodFile)
        let saved = try ExamLocalPDFStore.savePDF(from: goodFile, for: testPaperID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: saved.path))
        XCTAssertEqual(ExamLocalPDFStore.localPDFURL(for: testPaperID)?.lastPathComponent, "\(testPaperID).pdf")
    }
}
