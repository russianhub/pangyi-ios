import XCTest
@testable import PangyiCore

private struct SeededRandomNumberGenerator: RandomNumberGenerator {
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

final class AlphabetTests: XCTestCase {
    private func loadAlphabetDatasetData() throws -> Data {
        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let candidate = directory.appendingPathComponent("backend/data/russian-alphabet.json")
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
            domain: "AlphabetTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Unable to locate backend/data/russian-alphabet.json"]
        )
    }

    private func loadLetters() throws -> [RussianLetter] {
        let data = try loadAlphabetDatasetData()
        return try RussianAlphabet.decode(from: data)
    }

    func testAlphabetHas33LettersInCanonicalOrder() throws {
        let letters = try loadLetters()
        XCTAssertEqual(letters.count, 33)
        XCTAssertEqual(letters.map(\.order), Array(1...33))
        XCTAssertEqual(letters.map(\.uppercase), RussianAlphabet.canonicalUppercaseOrder)
        for letter in letters {
            XCTAssertEqual(letter.lowercase, letter.uppercase.lowercased())
        }
    }

    func testCategoryCountsMatchRussianStandard() throws {
        let letters = try loadLetters()
        let vowels = RussianAlphabet.filter(letters, by: .vowel)
        let consonants = RussianAlphabet.filter(letters, by: .consonant)
        let signs = RussianAlphabet.filter(letters, by: .sign)

        XCTAssertEqual(vowels.count, 10)
        XCTAssertEqual(consonants.count, 21)
        XCTAssertEqual(signs.count, 2)
        XCTAssertEqual(vowels.count + consonants.count + signs.count, 33)
    }

    func testEveryLetterHasAtLeastThreeExamplesAndTotalAtLeast99() throws {
        let letters = try loadLetters()
        var totalExamples = 0
        for letter in letters {
            XCTAssertGreaterThanOrEqual(
                letter.examples.count,
                3,
                "Letter \(letter.uppercase) should have at least 3 example words"
            )
            totalExamples += letter.examples.count
        }
        XCTAssertGreaterThanOrEqual(totalExamples, 99)
    }

    func testAllExampleWordsHaveValidStressIndicatorsAndMatchingPlainWords() throws {
        let letters = try loadLetters()
        for letter in letters {
            for example in letter.examples {
                XCTAssertFalse(example.word.isEmpty)
                XCTAssertFalse(example.meaningZh.isEmpty)
                XCTAssertFalse(example.meaningRu.isEmpty)
                XCTAssertTrue(
                    RussianAlphabet.containsStressIndicator(example.stressedWord),
                    "Example '\(example.stressedWord)' for \(letter.uppercase) must contain U+0301 or ё"
                )
                XCTAssertEqual(
                    RussianAlphabet.stripStressMarks(example.stressedWord),
                    example.word,
                    "Stripped stressedWord must equal plain word for \(example.word)"
                )
            }
        }
    }

    func testEveryExampleWordContainsItsTargetLetter() throws {
        let letters = try loadLetters()
        for letter in letters {
            for example in letter.examples {
                XCTAssertTrue(
                    example.word.lowercased().contains(letter.lowercase),
                    "Example '\(example.word)' should contain target letter '\(letter.lowercase)'"
                )
            }
        }
    }

    func testSpecialLettersHandling() throws {
        let letters = try loadLetters()
        let byUpper = Dictionary(uniqueKeysWithValues: letters.map { ($0.uppercase, $0) })

        let hardSign = try XCTUnwrap(byUpper["Ъ"])
        XCTAssertEqual(hardSign.category, .sign)
        XCTAssertTrue(hardSign.isSilentSign)
        XCTAssertFalse(hardSign.canStartNativeWord)
        XCTAssertNotNil(hardSign.specialNoteZh)
        for ex in hardSign.examples {
            XCTAssertFalse(ex.word.lowercased().hasPrefix("ъ"))
        }

        let softSign = try XCTUnwrap(byUpper["Ь"])
        XCTAssertEqual(softSign.category, .sign)
        XCTAssertTrue(softSign.isSilentSign)
        XCTAssertFalse(softSign.canStartNativeWord)
        XCTAssertNotNil(softSign.specialNoteZh)
        for ex in softSign.examples {
            XCTAssertFalse(ex.word.lowercased().hasPrefix("ь"))
        }

        let yery = try XCTUnwrap(byUpper["Ы"])
        XCTAssertEqual(yery.category, .vowel)
        XCTAssertFalse(yery.canStartNativeWord)
        for ex in yery.examples {
            XCTAssertFalse(ex.word.lowercased().hasPrefix("ы"))
        }

        let shortI = try XCTUnwrap(byUpper["Й"])
        XCTAssertEqual(shortI.category, .consonant)
        XCTAssertEqual(shortI.nameRu, "и краткое")

        let yo = try XCTUnwrap(byUpper["Ё"])
        XCTAssertEqual(yo.category, .vowel)
        XCTAssertNotNil(yo.specialNoteZh)
    }

    func testFilterByCategoryReturnsExpectedSubsets() throws {
        let letters = try loadLetters()
        XCTAssertEqual(RussianAlphabet.filter(letters, by: .all).count, 33)
        XCTAssertTrue(RussianAlphabet.filter(letters, by: .vowel).allSatisfy { $0.category == .vowel })
        XCTAssertTrue(RussianAlphabet.filter(letters, by: .consonant).allSatisfy { $0.category == .consonant })
        XCTAssertTrue(RussianAlphabet.filter(letters, by: .sign).allSatisfy { $0.category == .sign })
    }

    func testPreviousAndNextLetterNavigationBoundaries() throws {
        let letters = try loadLetters()
        let first = try XCTUnwrap(letters.first)
        let second = letters[1]
        let last = try XCTUnwrap(letters.last)
        let beforeLast = letters[letters.count - 2]

        XCTAssertNil(RussianAlphabet.previousLetter(before: first, in: letters))
        XCTAssertEqual(RussianAlphabet.nextLetter(after: first, in: letters)?.id, second.id)
        XCTAssertEqual(RussianAlphabet.previousLetter(before: last, in: letters)?.id, beforeLast.id)
        XCTAssertNil(RussianAlphabet.nextLetter(after: last, in: letters))
    }

    func testProgressCalculationAndContinueLearning() throws {
        let letters = try loadLetters()
        let emptyProgress = RussianAlphabet.progress(for: letters, masteredIDs: [])
        XCTAssertEqual(emptyProgress.masteredCount, 0)
        XCTAssertEqual(emptyProgress.totalCount, 33)
        XCTAssertEqual(emptyProgress.completionPercentage, 0)
        XCTAssertEqual(
            RussianAlphabet.continueLearningLetter(in: letters, masteredIDs: [])?.id,
            letters.first?.id
        )

        let masteredFirstTwo: Set<String> = [letters[0].id, letters[1].id]
        let partial = RussianAlphabet.progress(for: letters, masteredIDs: masteredFirstTwo)
        XCTAssertEqual(partial.masteredCount, 2)
        XCTAssertEqual(partial.masteredVowels, 1)
        XCTAssertEqual(partial.masteredConsonants, 1)
        XCTAssertEqual(
            RussianAlphabet.continueLearningLetter(in: letters, masteredIDs: masteredFirstTwo)?.id,
            letters[2].id
        )

        let allMastered = Set(letters.map(\.id))
        let completed = RussianAlphabet.progress(for: letters, masteredIDs: allMastered)
        XCTAssertTrue(completed.isCompleted)
        XCTAssertEqual(completed.completionPercentage, 100)
        XCTAssertEqual(
            RussianAlphabet.continueLearningLetter(in: letters, masteredIDs: allMastered)?.id,
            letters.first?.id
        )
    }

    func testQuizGeneratesTenQuestionsCoveringAllFourKinds() throws {
        let letters = try loadLetters()
        var rng = SeededRandomNumberGenerator(seed: 2026)
        let session = AlphabetQuizEngine.generateSession(
            from: letters,
            questionCount: AlphabetQuizEngine.defaultQuestionCount,
            ru: false,
            using: &rng
        )

        XCTAssertEqual(session.questions.count, 10)
        let kinds = Set(session.questions.map(\.kind))
        XCTAssertEqual(kinds, Set(AlphabetQuizKind.allCases))
    }

    func testQuizOptionsAreUniqueAndIncludeCorrectOption() throws {
        let letters = try loadLetters()
        var rng = SeededRandomNumberGenerator(seed: 42)
        let questions = AlphabetQuizEngine.generateQuestions(from: letters, count: 10, ru: true, using: &rng)

        for question in questions {
            let optionIDs = question.options.map(\.id)
            XCTAssertEqual(Set(optionIDs).count, optionIDs.count, "Duplicate option IDs in \(question.id)")
            XCTAssertTrue(optionIDs.contains(question.correctOptionID))
            if question.kind == .categoryClassify {
                XCTAssertEqual(question.options.count, 3)
            } else {
                XCTAssertEqual(question.options.count, 4)
            }
        }
    }

    func testExampleWordQuizDistractorsDoNotAppearInWord() throws {
        let letters = try loadLetters()
        var rng = SeededRandomNumberGenerator(seed: 99)
        let questions = AlphabetQuizEngine.generateQuestions(from: letters, count: 30, ru: false, using: &rng)
        let exampleQuestions = questions.filter { $0.kind == .exampleWordIdentify }
        XCTAssertFalse(exampleQuestions.isEmpty)

        for question in exampleQuestions {
            let plainWord = RussianAlphabet.stripStressMarks(question.promptPrimary).lowercased()
            XCTAssertTrue(plainWord.contains(question.targetLetter.lowercase))
            for option in question.options where option.id != question.correctOptionID {
                if let distractor = letters.first(where: { $0.id == option.id }) {
                    XCTAssertFalse(
                        plainWord.contains(distractor.lowercase),
                        "Distractor \(distractor.uppercase) should not appear in '\(plainWord)'"
                    )
                }
            }
        }
    }

    func testQuizSessionSubmissionDuplicateGuardAndAccuracy() throws {
        let letters = try loadLetters()
        var rng = SeededRandomNumberGenerator(seed: 7)
        var session = AlphabetQuizEngine.generateSession(from: letters, questionCount: 10, ru: false, using: &rng)

        for index in 0..<10 {
            let question = try XCTUnwrap(session.currentQuestion)
            if index < 7 {
                let firstRecord = session.submitAnswer(optionID: question.correctOptionID)
                XCTAssertEqual(firstRecord?.isCorrect, true)
                let duplicateRecord = session.submitAnswer(optionID: "invalid-or-second-tap")
                XCTAssertEqual(duplicateRecord?.selectedOptionID, question.correctOptionID)
            } else {
                let wrongOption = try XCTUnwrap(question.options.first { $0.id != question.correctOptionID })
                let record = session.submitAnswer(optionID: wrongOption.id)
                XCTAssertEqual(record?.isCorrect, false)
            }
            session.advance()
        }

        XCTAssertTrue(session.isFinished)
        let summary = session.summary
        XCTAssertEqual(summary.totalCount, 10)
        XCTAssertEqual(summary.correctCount, 7)
        XCTAssertEqual(summary.wrongRecords.count, 3)
        XCTAssertEqual(summary.accuracyPercentage, 70)
    }

    func testQuizHandlesEmptyAndSingleLetterInputsSafely() throws {
        var rng = SeededRandomNumberGenerator(seed: 123)
        let emptySession = AlphabetQuizEngine.generateSession(from: [], questionCount: 10, ru: false, using: &rng)
        XCTAssertTrue(emptySession.questions.isEmpty)
        XCTAssertTrue(emptySession.isFinished)
        XCTAssertNil(emptySession.currentQuestion)
        XCTAssertEqual(emptySession.summary.accuracyPercentage, 0)

        let letters = try loadLetters()
        let single = [try XCTUnwrap(letters.first)]
        let singleSession = AlphabetQuizEngine.generateSession(from: single, questionCount: 3, ru: false, using: &rng)
        XCTAssertEqual(singleSession.questions.count, 3)
        XCTAssertNotNil(singleSession.currentQuestion)
        XCTAssertTrue(singleSession.questions.allSatisfy { $0.options.count >= 2 })
    }

    func testUnansweredQuestionCannotBeSkipped() throws {
        var session = AlphabetQuizEngine.generateSession(from: try loadLetters(), questionCount: 1)
        XCTAssertNil(session.submitAnswer(optionID: "missing"))
        session.advance()
        XCTAssertEqual(session.currentIndex, 0)
        XCTAssertNotNil(session.currentQuestion)
    }

    func testSmallPoolHasExactlyOneMatchingOption() throws {
        let letters = try loadLetters()
        let target = try XCTUnwrap(letters.first)
        let subset = letters.filter { letter in
            letter.id == target.id || target.examples.contains { $0.word.lowercased().contains(letter.lowercase) }
        }
        var rng = SeededRandomNumberGenerator(seed: 25)
        let questions = AlphabetQuizEngine.generateQuestions(
            from: Array(subset.prefix(3)), focusLetters: [target], count: 40, using: &rng
        )
        for question in questions where question.kind == .exampleWordIdentify {
            let word = RussianAlphabet.stripStressMarks(question.promptPrimary).lowercased()
            let matching = subset.filter { word.contains($0.lowercase) }.map(\.id)
            XCTAssertEqual(question.options.map(\.id).filter { matching.contains($0) }, [target.id])
        }
    }

    func testStripStressMarksPreservesBaseRussianText() {
        let stressed = "объявле\u{0301}ние"
        XCTAssertTrue(RussianAlphabet.containsStressIndicator(stressed))
        XCTAssertEqual(RussianAlphabet.stripStressMarks(stressed), "объявление")
        XCTAssertTrue(RussianAlphabet.containsStressIndicator("самолёт"))
        XCTAssertFalse(RussianAlphabet.containsStressIndicator("дом"))
    }

    func testDecodeSupportsWrappedDatasetAndRawArray() throws {
        let letters = try loadLetters()
        let encoder = JSONEncoder()

        let wrappedData = try encoder.encode(RussianAlphabetDataset(letters: Array(letters.reversed())))
        let decodedWrapped = try RussianAlphabet.decode(from: wrappedData)
        XCTAssertEqual(decodedWrapped.map(\.order), Array(1...33))

        let rawArrayData = try encoder.encode(Array(letters.reversed()))
        let decodedRaw = try RussianAlphabet.decode(from: rawArrayData)
        XCTAssertEqual(decodedRaw.map(\.order), Array(1...33))
    }

    func testAlphabetListeningQuizBuilderGeneratesQuestionsFrom33Letters() throws {
        let letters = try loadLetters()
        XCTAssertEqual(letters.count, 33)
        let questions = AlphabetListeningQuizBuilder.buildQuestions(from: letters, limit: 10)
        XCTAssertEqual(questions.count, 10)
        for q in questions {
            XCTAssertEqual(q.options.count, 4)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
            XCTAssertEqual(q.options[q.correctIndex].id, q.target.id)
        }
    }

    func testAlphabetListeningMistakesStorePersistsAndClears() {
        let suiteName = "pangyi.alphabet.mistakes.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertTrue(AlphabetListeningMistakesStore.load(defaults: defaults).isEmpty)
        AlphabetListeningMistakesStore.recordWrong(letterID: "shcha", defaults: defaults)
        AlphabetListeningMistakesStore.recordWrong(letterID: "yery", defaults: defaults)
        AlphabetListeningMistakesStore.recordWrong(letterID: "shcha", defaults: defaults)
        XCTAssertEqual(AlphabetListeningMistakesStore.load(defaults: defaults), ["shcha", "yery"])
        AlphabetListeningMistakesStore.clear(defaults: defaults)
        XCTAssertTrue(AlphabetListeningMistakesStore.load(defaults: defaults).isEmpty)
    }
}
