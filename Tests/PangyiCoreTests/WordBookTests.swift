import XCTest
@testable import PangyiCore

private struct DeterministicRNG: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

final class WordBookTests: XCTestCase {
    private func loadWordBooksJSONData() throws -> Data {
        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let candidate = directory.appendingPathComponent("backend/data/wordbooks.json")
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
            domain: "WordBookTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Unable to locate backend/data/wordbooks.json"]
        )
    }

    private func loadDataset() throws -> WordBookDataset {
        let data = try loadWordBooksJSONData()
        return try WordBookDataset.decode(from: data)
    }

    private func countRussianVowels(in word: String) -> Int {
        let vowels: Set<Character> = ["а", "е", "ё", "и", "о", "у", "ы", "э", "ю", "я"]
        return word.lowercased().filter { vowels.contains($0) }.count
    }

    func testDecodeRealDatasetStructureAnd3x20Counts() throws {
        let dataset = try loadDataset()
        XCTAssertEqual(dataset.version, 1)
        XCTAssertEqual(dataset.language, "ru")
        XCTAssertEqual(dataset.books.count, 5)
        XCTAssertEqual(dataset.books.map(\.id), ["daily", "campus", "travel", "shopping", "health"])

        for book in dataset.books {
            XCTAssertTrue(["A1", "A2"].contains(book.level), "Book \(book.id) should be A1 or A2")
            XCTAssertEqual(book.words.count, 20, "Book \(book.id) should have 20 words")
        }
        XCTAssertEqual(dataset.books.flatMap(\.words).count, 100)
    }

    func testDatasetWordIDsAreGloballyUniqueAndNonEmpty() throws {
        let dataset = try loadDataset()
        let allWords = dataset.books.flatMap(\.words)
        let uniqueIDs = Set(allWords.map(\.id))
        XCTAssertEqual(uniqueIDs.count, allWords.count)

        for word in allWords {
            XCTAssertFalse(word.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(word.lemma.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(word.stressed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(word.posZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(word.posRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(word.meaningZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(word.exampleRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(word.exampleZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    func testStressedFormsMatchLemmasAndPreserveYo() throws {
        let dataset = try loadDataset()
        let allWords = dataset.books.flatMap(\.words)
        var yoWordsCount = 0

        for word in allWords {
            XCTAssertEqual(
                RussianTextProcessor.normalizeRussianWord(word.stressed),
                RussianTextProcessor.normalizeRussianWord(word.lemma),
                "Normalized stressed must match normalized lemma for \(word.id)"
            )
            XCTAssertEqual(
                RussianTextProcessor.stripAcuteAccents(from: word.stressed),
                word.lemma,
                "Removing U+0301 from stressed must equal lemma for \(word.id)"
            )
            if countRussianVowels(in: word.lemma) > 1 {
                let hasStress = word.stressed.unicodeScalars.contains(where: { $0.value == 0x0301 })
                    || word.stressed.lowercased().contains("ё")
                XCTAssertTrue(hasStress, "Multi-syllable word '\(word.stressed)' must mark stress")
            }
            if word.lemma.lowercased().contains("ё") {
                yoWordsCount += 1
            }
        }
        XCTAssertGreaterThanOrEqual(yoWordsCount, 4)
    }

    func testDecodeRejectsEmptyOrMalformedData() {
        XCTAssertThrowsError(try WordBookDataset.decode(from: Data()))
        XCTAssertThrowsError(try WordBookDataset.decode(from: Data("{bad json".utf8)))

        let zeroVersion = #"{"version":0,"language":"ru","books":[]}"#
        XCTAssertThrowsError(try WordBookDataset.decode(from: Data(zeroVersion.utf8))) { error in
            XCTAssertEqual(error as? WordBookDecodeError, .invalidVersion(0))
        }

        let emptyBooks = #"{"version":1,"language":"ru","books":[]}"#
        XCTAssertThrowsError(try WordBookDataset.decode(from: Data(emptyBooks.utf8))) { error in
            XCTAssertEqual(error as? WordBookDecodeError, .emptyBooks)
        }
    }

    func testDecodeRejectsDuplicateIDsAndStressedMismatch() throws {
        let sampleWord = WordEntry(
            id: "dup-1",
            lemma: "утро",
            stressed: "у\u{0301}тро",
            posZh: "名词",
            posRu: "сущ.",
            meaningZh: "早晨",
            exampleRu: "Доброе утро!",
            exampleZh: "早上好！"
        )

        let dupBookDataset = WordBookDataset(
            version: 1,
            language: "ru",
            books: [
                WordBook(id: "same", titleZh: "一", titleRu: "Один", level: "A1", words: [sampleWord]),
                WordBook(id: "same", titleZh: "二", titleRu: "Два", level: "A1", words: [sampleWord])
            ]
        )
        let dupBookData = try JSONEncoder().encode(dupBookDataset)
        XCTAssertThrowsError(try WordBookDataset.decode(from: dupBookData)) { error in
            XCTAssertEqual(error as? WordBookDecodeError, .duplicateBookID("same"))
        }

        let dupWordDataset = WordBookDataset(
            version: 1,
            language: "ru",
            books: [
                WordBook(id: "b1", titleZh: "一", titleRu: "Один", level: "A1", words: [sampleWord]),
                WordBook(id: "b2", titleZh: "二", titleRu: "Два", level: "A1", words: [sampleWord])
            ]
        )
        let dupWordData = try JSONEncoder().encode(dupWordDataset)
        XCTAssertThrowsError(try WordBookDataset.decode(from: dupWordData)) { error in
            XCTAssertEqual(error as? WordBookDecodeError, .duplicateWordID("dup-1"))
        }

        let mismatchWord = WordEntry(
            id: "bad-1",
            lemma: "утро",
            stressed: "ве\u{0301}чер",
            posZh: "名词",
            posRu: "сущ.",
            meaningZh: "早晨",
            exampleRu: "Доброе утро!",
            exampleZh: "早上好！"
        )
        let mismatchDataset = WordBookDataset(
            version: 1,
            language: "ru",
            books: [WordBook(id: "b1", titleZh: "一", titleRu: "Один", level: "A1", words: [mismatchWord])]
        )
        let mismatchData = try JSONEncoder().encode(mismatchDataset)
        XCTAssertThrowsError(try WordBookDataset.decode(from: mismatchData)) { error in
            XCTAssertEqual(
                error as? WordBookDecodeError,
                .stressedLemmaMismatch(wordID: "bad-1", lemma: "утро", stressed: "ве\u{0301}чер")
            )
        }
    }

    func testShelfSearchAndThemeFiltering() throws {
        let books = try loadDataset().books
        XCTAssertEqual(WordBookShelfHelper.filterBooks(books, query: "校园").map(\.id), ["campus"])
        XCTAssertEqual(WordBookShelfHelper.filterBooks(books, query: "самолёт").map(\.id), ["travel"])
        XCTAssertEqual(WordBookShelfHelper.filterBooks(books, query: "", themeID: "daily").map(\.id), ["daily"])
        XCTAssertTrue(WordBookShelfHelper.filterBooks(books, query: "不存在的词书").isEmpty)
    }

    func testFlashcardRoundSizeClampsToRemainingWords() throws {
        let daily = try XCTUnwrap(loadDataset().books.first(where: { $0.id == "daily" }))
        var memory = WordBooksMemoryState()

        for word in daily.words.prefix(17) {
            memory.markWordKnown(bookID: daily.id, wordID: word.id)
        }

        let round = memory.startNewFlashcardRound(for: daily, roundSize: .ten)
        XCTAssertEqual(round.words.count, 3, "Only 3 remaining words should be selected when 17/20 are mastered")
    }

    func testFlashcardFlipDoesNotCountAsProgressAndDuplicateMarkIsSafe() throws {
        let daily = try XCTUnwrap(loadDataset().books.first(where: { $0.id == "daily" }))
        var round = WordFlashcardRound(bookID: daily.id, words: Array(daily.words.prefix(2)))
        var progress = WordBookProgress(bookID: daily.id)

        round.reveal()
        round.reveal()
        XCTAssertTrue(round.isRevealed)
        XCTAssertEqual(round.completedCount, 0)
        XCTAssertEqual(progress.masteredCount(in: daily), 0)

        let first = try XCTUnwrap(round.markKnown())
        progress.markKnown(wordID: first.id)
        progress.markKnown(wordID: first.id)
        XCTAssertEqual(progress.masteredCount(in: daily), 1)
        XCTAssertEqual(round.knownWordIDs.count, 1)

        XCTAssertNil(round.markKnown())
        XCTAssertNil(round.markAgain())
        XCTAssertEqual(round.completedCount, 1)
        round.reveal()
        let second = try XCTUnwrap(round.markAgain())
        progress.markAgain(wordID: second.id)
        XCTAssertEqual(progress.masteredCount(in: daily), 1)
        XCTAssertTrue(round.isFinished)
        XCTAssertNil(round.markKnown())
    }

    func testSwitchingBooksPreservesIndependentProgressAndActiveRounds() throws {
        let books = try loadDataset().books
        let daily = books[0]
        let campus = books[1]
        var memory = WordBooksMemoryState()

        memory.selectActiveBook(daily.id)
        var dailyRound = memory.startNewFlashcardRound(for: daily, roundSize: .five)
        dailyRound.reveal()
        if let known = dailyRound.markKnown() {
            memory.markWordKnown(bookID: daily.id, wordID: known.id)
        }
        memory.updateFlashcardRound(dailyRound)

        memory.selectActiveBook(campus.id)
        var campusRound = memory.startNewFlashcardRound(for: campus, roundSize: .ten)
        campusRound.reveal()
        if let known1 = campusRound.markKnown() {
            memory.markWordKnown(bookID: campus.id, wordID: known1.id)
        }
        campusRound.reveal()
        if let known2 = campusRound.markKnown() {
            memory.markWordKnown(bookID: campus.id, wordID: known2.id)
        }
        memory.updateFlashcardRound(campusRound)

        XCTAssertEqual(memory.progress(for: daily.id).masteredCount(in: daily), 1)
        XCTAssertEqual(memory.progress(for: campus.id).masteredCount(in: campus), 2)
        XCTAssertEqual(memory.activeRound(for: daily.id)?.currentIndex, 1)
        XCTAssertEqual(memory.activeRound(for: campus.id)?.currentIndex, 2)
    }

    func testSpellingValidationIgnoresWhitespaceCaseAndStressButPreservesYo() {
        XCTAssertTrue(WordBookShelfHelper.isSpellingMatch(input: "  У\u{0301}ТРО  ", expectedLemma: "утро"))
        XCTAssertTrue(WordBookShelfHelper.isSpellingMatch(input: " СаМоЛёТ\n", expectedLemma: "самолёт"))
        XCTAssertTrue(WordBookShelfHelper.isSpellingMatch(input: "учёба", expectedLemma: "учёба"))

        XCTAssertFalse(WordBookShelfHelper.isSpellingMatch(input: "самолет", expectedLemma: "самолёт"))
        XCTAssertFalse(WordBookShelfHelper.isSpellingMatch(input: "учеба", expectedLemma: "учёба"))
        XCTAssertFalse(WordBookShelfHelper.isSpellingMatch(input: "   ", expectedLemma: "утро"))
    }

    func testQuizGeneratesAllFourKindsWithUniqueUnambiguousOptions() throws {
        let daily = try XCTUnwrap(loadDataset().books.first(where: { $0.id == "daily" }))
        var rng = DeterministicRNG(seed: 2026)
        let session = WordQuizEngine.generateSession(from: daily.words, questionCount: 10, ru: false, using: &rng)

        XCTAssertEqual(session.questions.count, 10)
        XCTAssertEqual(Set(session.questions.map(\.kind)), Set(WordQuizKind.allCases))

        for question in session.questions where question.isChoiceQuestion {
            let optionIDs = question.options.map(\.id)
            let optionLabels = question.options.map(\.label)
            XCTAssertEqual(Set(optionIDs).count, optionIDs.count)
            XCTAssertEqual(Set(optionLabels).count, optionLabels.count)
            XCTAssertNotNil(question.correctOptionID)
            XCTAssertTrue(optionIDs.contains(question.correctOptionID ?? ""))
            XCTAssertGreaterThanOrEqual(question.options.count, 2)
        }
    }

    func testListeningQuestionDoesNotLeakAnswerAndSupportsPenaltyFreeReplacement() throws {
        let travel = try XCTUnwrap(loadDataset().books.first(where: { $0.id == "travel" }))
        var rng = DeterministicRNG(seed: 11)
        let listenQuestion = WordQuizEngine.buildQuestion(
            index: 0,
            kind: .listenAndChoose,
            target: travel.words[0],
            allWords: travel.words,
            ru: false,
            using: &rng
        )

        XCTAssertEqual(listenQuestion.kind, .listenAndChoose)
        XCTAssertFalse(listenQuestion.promptPrimary.lowercased().contains(travel.words[0].lemma.lowercased()))
        XCTAssertFalse(listenQuestion.promptPrimary.contains(travel.words[0].meaningZh))
        XCTAssertNil(listenQuestion.promptSecondary)
        XCTAssertEqual(listenQuestion.audioText, travel.words[0].lemma)

        var session = WordQuizSession(questions: [listenQuestion])
        let replaced = session.replaceCurrentAudioQuestionWithoutPenalty(from: travel.words, ru: false, using: &rng)
        XCTAssertTrue(replaced)
        XCTAssertNotEqual(session.currentQuestion?.kind, .listenAndChoose)
        XCTAssertEqual(session.records.count, 0)
        XCTAssertEqual(session.currentQuestion?.targetWord.id, travel.words[0].id)
    }

    func testQuizHandlesSmallWordListsAndSingleWordWithoutInfiniteLoop() throws {
        let daily = try XCTUnwrap(loadDataset().books.first(where: { $0.id == "daily" }))
        var rng = DeterministicRNG(seed: 55)

        let emptySession = WordQuizEngine.generateSession(from: [], questionCount: 10, ru: false, using: &rng)
        XCTAssertTrue(emptySession.questions.isEmpty)
        XCTAssertTrue(emptySession.isFinished)

        let singleWord = [daily.words[0]]
        let singleSession = WordQuizEngine.generateSession(from: singleWord, questionCount: 5, ru: false, using: &rng)
        XCTAssertEqual(singleSession.questions.count, 1)
        XCTAssertEqual(singleSession.questions.first?.kind, .spelling)

        let twoWords = Array(daily.words.prefix(2))
        let twoSession = WordQuizEngine.generateSession(from: twoWords, questionCount: 2, ru: false, using: &rng)
        XCTAssertEqual(twoSession.questions.count, 2)
        for q in twoSession.questions where q.isChoiceQuestion {
            XCTAssertEqual(q.options.count, 2)
        }
    }

    func testCannotSkipAnUnansweredQuizQuestion() throws {
        let book = try XCTUnwrap(loadDataset().books.first)
        var quiz = WordQuizEngine.generateSession(from: book.words, questionCount: 1)
        quiz.advance()
        XCTAssertNotNil(quiz.currentQuestion)
        XCTAssertEqual(quiz.currentIndex, 0)
        XCTAssertTrue(quiz.records.isEmpty)
    }

    func testQuizDuplicateSubmissionGuardAndAccuracyCalculation() throws {
        let campus = try XCTUnwrap(loadDataset().books.first(where: { $0.id == "campus" }))
        var rng = DeterministicRNG(seed: 88)
        var session = WordQuizEngine.generateSession(from: campus.words, questionCount: 5, ru: false, using: &rng)

        for idx in 0..<5 {
            let question = try XCTUnwrap(session.currentQuestion)
            let shouldAnswerCorrectly = idx < 3
            if question.isChoiceQuestion {
                let targetID = shouldAnswerCorrectly
                    ? try XCTUnwrap(question.correctOptionID)
                    : try XCTUnwrap(question.options.first(where: { $0.id != question.correctOptionID })?.id)
                let first = session.submitChoice(optionID: targetID)
                let duplicate = session.submitChoice(optionID: "ignored")
                XCTAssertEqual(first?.isCorrect, shouldAnswerCorrectly)
                XCTAssertEqual(duplicate?.selectedOptionID, targetID)
            } else {
                let input = shouldAnswerCorrectly ? question.targetWord.lemma : "неправильно"
                let first = session.submitSpelling(input)
                let duplicate = session.submitSpelling("other")
                XCTAssertEqual(first?.isCorrect, shouldAnswerCorrectly)
                XCTAssertEqual(duplicate?.typedAnswer, input)
            }
            session.advance()
        }

        XCTAssertTrue(session.isFinished)
        XCTAssertEqual(session.summary.totalCount, 5)
        XCTAssertEqual(session.summary.correctCount, 3)
        XCTAssertEqual(session.summary.wrongRecords.count, 2)
        XCTAssertEqual(session.summary.accuracyPercentage, 60)
    }

    func testQuizWrongWordsRetrySessionTargetsOnlyMissedWords() throws {
        let travel = try XCTUnwrap(loadDataset().books.first(where: { $0.id == "travel" }))
        let missed = Array(travel.words.prefix(2))
        let missedIDs = Set(missed.map(\.id))
        var rng = DeterministicRNG(seed: 303)

        let retrySession = WordQuizEngine.generateSession(
            from: travel.words,
            focusWords: missed,
            questionCount: missed.count,
            ru: true,
            using: &rng
        )
        XCTAssertEqual(retrySession.questions.count, 2)
        XCTAssertTrue(retrySession.questions.allSatisfy { missedIDs.contains($0.targetWord.id) })
        for question in retrySession.questions where question.isChoiceQuestion {
            XCTAssertEqual(question.options.count, 4, "Retry quiz should still draw distractors from the full book")
        }
    }

    func testMakeStudyItemMapsWordFieldsAccurately() throws {
        let word = try XCTUnwrap(loadDataset().books.first?.words.first)
        let item = word.makeStudyItem()
        XCTAssertFalse(item.id.isEmpty)
        XCTAssertEqual(item.russianText, word.lemma)
        XCTAssertEqual(item.stressedText, word.stressed)
        XCTAssertEqual(item.lemma, word.lemma)
        XCTAssertEqual(item.chineseMeaning, word.meaningZh)
        XCTAssertEqual(item.contextSentence, word.exampleRu)
    }

    func testBookRemovalFromShelfShiftsActiveBookSafely() throws {
        let books = try loadDataset().books
        var memory = WordBooksMemoryState()
        memory.addBook(books[0].id)
        memory.addBook(books[1].id)
        XCTAssertEqual(memory.activeBookID, books[0].id)

        memory.removeBook(books[0].id)
        XCTAssertFalse(memory.isInShelf(bookID: books[0].id))
        XCTAssertEqual(memory.activeBookID, books[1].id)

        memory.removeBook(books[1].id)
        XCTAssertTrue(memory.shelfBookIDs.isEmpty)
        XCTAssertNil(memory.activeBookID)
    }

    func testWordBookProgressPersistsPerBookWithoutCrossBookLeakage() {
        let suiteName = "pangyi.wordbooks.persist.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var state = WordBooksMemoryState()
        state.selectActiveBook("daily")
        state.markWordKnown(bookID: "daily", wordID: "d-1")
        state.recordQuizOutcome(bookID: "daily", wordID: "d-2", isCorrect: false)
        state.selectActiveBook("campus")
        state.markWordKnown(bookID: "campus", wordID: "c-1")
        state.save(to: defaults)

        let reloaded = WordBooksMemoryState.load(from: defaults)
        XCTAssertEqual(reloaded.activeBookID, "campus")
        XCTAssertEqual(reloaded.progress(for: "daily").masteredWordIDs, Set(["d-1"]))
        XCTAssertEqual(reloaded.progress(for: "daily").wrongWordIDs, Set(["d-2"]))
        XCTAssertEqual(reloaded.progress(for: "daily").lastWordID, "d-2")
        XCTAssertEqual(reloaded.progress(for: "campus").masteredWordIDs, Set(["c-1"]))
        XCTAssertTrue(reloaded.progress(for: "campus").wrongWordIDs.isEmpty)
        XCTAssertFalse(reloaded.progress(for: "campus").masteredWordIDs.contains("d-1"))
    }

func testEnsureFlashcardRoundFocusingLastWordID() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/wordbooks.json"))
        let books = try WordBookDataset.decode(from: data).books
        guard let book = books.first, let targetWord = book.words.last else {
            XCTFail("Expected non-empty wordbooks.json")
            return
        }

        var state = WordBooksMemoryState()
        state.selectActiveBook(book.id)
        _ = state.ensureFlashcardRound(for: book, roundSize: .five)
        let focused = state.ensureFlashcardRound(for: book, focusingWordID: targetWord.id, roundSize: .five)
        XCTAssertEqual(focused.currentWord?.id, targetWord.id)
    }

    func testCustomWordBookStoreCRUDAndDeduplication() {
        let suite = "pangyi.test.customdecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let deck = CustomWordBookDeck(id: "d1", title: "  考前高频  ", wordIDs: ["w1", "w2", "w1", ""])
        XCTAssertEqual(deck.title, "考前高频")
        XCTAssertEqual(deck.wordIDs, ["w1", "w2"])

        let afterAdd = CustomWordBookStore.upsert(deck, defaults: defaults)
        XCTAssertEqual(afterAdd.count, 1)
        XCTAssertEqual(afterAdd.first?.wordIDs, ["w1", "w2"])

        let afterRemove = CustomWordBookStore.remove(id: "d1", defaults: defaults)
        XCTAssertTrue(afterRemove.isEmpty)
    }
}
