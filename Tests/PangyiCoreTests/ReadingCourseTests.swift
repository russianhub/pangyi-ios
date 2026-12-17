import XCTest
@testable import PangyiCore

final class ReadingCourseTests: XCTestCase {
    private func sampleArticle(version: Int = 1) -> ReadingArticle {
        ReadingArticle(
            id: "a1-morning-tea",
            version: version,
            level: .a1,
            topicRu: "Утро",
            topicZh: "清晨",
            titleRu: "Утренний чай",
            titleZh: "清晨热茶",
            summaryRu: "Короткий рассказ",
            summaryZh: "简短故事",
            estimatedMinutes: 2,
            paragraphs: [
                ReadingParagraph(index: 0, sentences: [
                    ReadingSentence(id: "s1", ruText: "Утром я пью чай.", stressedRu: "У\u{0301}тром я пью чай.", zhText: "早上我喝茶。"),
                    ReadingSentence(id: "s2", ruText: "На кухне тихо.", stressedRu: "На ку\u{0301}хне ти\u{0301}хо.", zhText: "厨房里很安静。")
                ])
            ],
            keywords: [
                ReadingKeyword(word: "кухня", stressed: "ку\u{0301}хня", pos: "名词", zh: "厨房")
            ],
            questions: [
                ReadingQuestion(id: "q1", promptZh: "题1", promptRu: "В1", optionsZh: ["A", "B"], optionsRu: ["A", "B"], correctIndex: 0, explanationZh: "解1", explanationRu: "О1"),
                ReadingQuestion(id: "q2", promptZh: "题2", promptRu: "В2", optionsZh: ["A", "B"], optionsRu: ["A", "B"], correctIndex: 1, explanationZh: "解2", explanationRu: "О2"),
                ReadingQuestion(id: "q3", promptZh: "题3", promptRu: "В3", optionsZh: ["A", "B"], optionsRu: ["A", "B"], correctIndex: 0, explanationZh: "解3", explanationRu: "О3")
            ]
        )
    }

    func testArticleSummarySeparatesMetadataFromFullBody() {
        let article = sampleArticle()
        let summary = article.makeSummary()
        XCTAssertEqual(summary.id, article.id)
        XCTAssertEqual(summary.version, 1)
        XCTAssertEqual(summary.paragraphCount, 1)
        XCTAssertEqual(summary.sentenceCount, 2)
        XCTAssertEqual(summary.questionCount, 3)
        XCTAssertTrue(ReadingValidator.isValid(article: article))
    }

    func testReadingNoteDetectsStaleVersionAndOutOfBoundsAnchor() {
        let v1 = sampleArticle(version: 1)
        let v2 = sampleArticle(version: 2)

        let note = ReadingNote(
            id: "n1",
            articleID: v1.id,
            articleTitleZh: v1.titleZh,
            articleTitleRu: v1.titleRu,
            articleVersion: 1,
            paragraphIndex: 0,
            sentenceRange: ReadingSentenceRange(startSentenceIndex: 0, endSentenceIndex: 1),
            excerptRu: "У\u{0301}тром я пью чай.",
            excerptZh: "早上我喝茶。",
            noteText: "注意重音",
            isFavoriteExcerpt: true
        )

        XCTAssertFalse(note.isAnchorOutdated(for: v1))
        XCTAssertTrue(note.isAnchorOutdated(for: v2))

        let outOfBoundsNote = ReadingNote(
            id: "n2",
            articleID: v1.id,
            articleTitleZh: v1.titleZh,
            articleTitleRu: v1.titleRu,
            articleVersion: 1,
            paragraphIndex: 0,
            sentenceRange: ReadingSentenceRange(startSentenceIndex: 0, endSentenceIndex: 5),
            excerptRu: "test",
            excerptZh: "测试",
            noteText: ""
        )
        XCTAssertTrue(outOfBoundsNote.isAnchorOutdated(for: v1))

        let studyItem = note.makeFavoriteStudyItem()
        XCTAssertEqual(studyItem.id, "reading:excerpt:n1")
        XCTAssertEqual(studyItem.russianText, "Утром я пью чай.")
    }

    func testTokenizerHandlesAccentsHyphensEmojiMixedTextAndRepeatedWords() {
        let sentence = "В поликли\u{0301}нике № 4 врач сказа\u{0301}л по-ру\u{0301}сски 🏥, что другой врач при\u{0301}мет в 15:00（下午三点）."
        let words = RussianTextProcessor.extractRussianWords(from: sentence)
        let normalized = words.map(\.normalized)

        XCTAssertTrue(normalized.contains("поликлинике"))
        XCTAssertTrue(normalized.contains("по-русски"))
        XCTAssertTrue(words.first(where: { $0.normalized == "поликлинике" })?.hasAcuteAccent == true)

        let doctorTokens = words.filter { $0.normalized == "врач" }
        XCTAssertEqual(doctorTokens.count, 2)
        XCTAssertNotEqual(doctorTokens[0].utf16Range, doctorTokens[1].utf16Range)
        XCTAssertNotEqual(doctorTokens[0], doctorTokens[1])
    }

    func testNewsValidatorRejectsRealNewsWithoutVerifiedHttpsSource() {
        let fakeRealNews = ReadingNewsItem(
            id: "bad-news",
            publishedDate: "2026-12-12",
            topic: "city",
            topicZh: "城市",
            topicRu: "Город",
            titleRu: "Заголовок",
            titleZh: "标题",
            summaryRu: "Описание",
            summaryZh: "摘要",
            isSampleExercise: false,
            sourceNameZh: "未核实来源",
            sourceNameRu: "Непроверенный источник",
            sourceURL: nil,
            sentences: [ReadingSentence(id: "s1", ruText: "Текст.", stressedRu: "Текст.", zhText: "正文。")],
            keywords: []
        )
        let invalidPayload = ReadingNewsPayload(version: 1, language: "ru", items: [fakeRealNews])
        XCTAssertFalse(ReadingValidator.isValid(news: invalidPayload))

        let validSample = ReadingNewsItem(
            id: "sample-news",
            publishedDate: "2026-12-12",
            topic: "city",
            topicZh: "城市",
            topicRu: "Город",
            titleRu: "Пример",
            titleZh: "示例",
            summaryRu: "Описание",
            summaryZh: "摘要",
            isSampleExercise: true,
            sourceNameZh: "旁译原创示例",
            sourceNameRu: "Учебный пример Pangyi",
            sourceURL: nil,
            sentences: [ReadingSentence(id: "s1", ruText: "Текст.", stressedRu: "Текст.", zhText: "正文。")],
            keywords: []
        )
        let validPayload = ReadingNewsPayload(version: 1, language: "ru", items: [validSample])
        XCTAssertTrue(ReadingValidator.isValid(news: validPayload))
    }

    func testReadingClozeBuilderProducesThreeClozeQuestionsPerArticle() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/reading-articles.json"))
        struct ReadingArticlesFile: Decodable { let articles: [ReadingArticle] }
        let decoded = try JSONDecoder().decode(ReadingArticlesFile.self, from: data)
        XCTAssertEqual(decoded.articles.count, 9)
        for article in decoded.articles {
            XCTAssertEqual(article.questions.count, 3)
            let cloze = ReadingClozeBuilder.buildQuestions(for: article, count: 3)
            XCTAssertEqual(cloze.count, 3, "Expected 3 cloze questions for \(article.id)")
            for item in cloze {
                XCTAssertTrue(item.sentenceMaskedRu.contains("___"))
                XCTAssertGreaterThanOrEqual(item.options.count, 2)
                XCTAssertTrue(item.options.indices.contains(item.correctIndex))
                XCTAssertEqual(item.options[item.correctIndex], item.answer)
            }
        }
    }

    func testReadingClozeProgressStoreIsolatesArticlesAndPersistsCorrectness() {
        let suiteName = "pangyi.reading.cloze.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        _ = ReadingClozeProgressStore.record(
            articleID: "a1-morning",
            clozeID: "c1",
            selectedIndex: 2,
            isCorrect: true,
            defaults: defaults
        )
        _ = ReadingClozeProgressStore.record(
            articleID: "a2-train",
            clozeID: "c1",
            selectedIndex: 0,
            isCorrect: false,
            defaults: defaults
        )

        let m = ReadingClozeProgressStore.load(articleID: "a1-morning", defaults: defaults)
        let t = ReadingClozeProgressStore.load(articleID: "a2-train", defaults: defaults)
        XCTAssertEqual(m["c1"], ReadingClozeAnswer(selectedIndex: 2, isCorrect: true))
        XCTAssertEqual(t["c1"], ReadingClozeAnswer(selectedIndex: 0, isCorrect: false))
        XCTAssertTrue(ReadingClozeProgressStore.load(articleID: "b1-other", defaults: defaults).isEmpty)
    }

    func testReadingArticleVocabularyOverlapNormalizesStressAndYo() {
        let s = ReadingSentence(id: "s1", ruText: "Ёлка и книга, книга!", stressedRu: "Ёлка и кни́га!", zhText: "云杉和书")
        let article = ReadingArticle(
            id: "a1", version: 1, level: .a1,
            topicRu: "Т", topicZh: "题", titleRu: "З", titleZh: "标",
            summaryRu: "К", summaryZh: "摘", estimatedMinutes: 2,
            paragraphs: [ReadingParagraph(index: 0, sentences: [s])],
            keywords: [], questions: []
        )
        let saved = [StudyItem(kind: .word, russianText: "е́лка", chineseMeaning: "云杉")]
        let overlap = article.vocabularyOverlap(with: saved)
        XCTAssertEqual(overlap.uniqueWordCount, 3)
        XCTAssertEqual(overlap.savedWordCount, 1)
    }
}
