import Foundation

public enum WordRoundSize: Int, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case five = 5
    case ten = 10
    case twenty = 20

    public var id: Int { rawValue }

    public func title(ru: Bool) -> String {
        ru ? "\(rawValue) слов" : "\(rawValue) 词"
    }
}

public struct WordBookProgress: Codable, Hashable, Sendable {
    public let bookID: String
    public private(set) var masteredWordIDs: Set<String>
    public private(set) var reviewWordIDs: Set<String>
    public private(set) var wrongWordIDs: Set<String>
    public var lastWordID: String?

    public init(
        bookID: String,
        masteredWordIDs: Set<String> = [],
        reviewWordIDs: Set<String> = [],
        wrongWordIDs: Set<String> = [],
        lastWordID: String? = nil
    ) {
        self.bookID = bookID
        self.masteredWordIDs = masteredWordIDs
        self.reviewWordIDs = reviewWordIDs
        self.wrongWordIDs = wrongWordIDs
        self.lastWordID = lastWordID
    }

    public func unlearnedCount(in book: WordBook) -> Int {
        let touched = masteredWordIDs.union(reviewWordIDs).union(wrongWordIDs)
        return book.words.filter { !touched.contains($0.id) }.count
    }

    public func masteredCount(in book: WordBook) -> Int {
        let validIDs = Set(book.words.map(\.id))
        return masteredWordIDs.intersection(validIDs).count
    }

    public func completionFraction(in book: WordBook) -> Double {
        guard !book.words.isEmpty else { return 0 }
        return min(max(Double(masteredCount(in: book)) / Double(book.words.count), 0), 1)
    }

    public func completionPercentage(in book: WordBook) -> Int {
        Int((completionFraction(in: book) * 100).rounded())
    }

    public func remainingWords(in book: WordBook) -> [WordEntry] {
        let unmastered = book.words.filter { !masteredWordIDs.contains($0.id) }
        let needReview = unmastered.filter { reviewWordIDs.contains($0.id) }
        let fresh = unmastered.filter { !reviewWordIDs.contains($0.id) }
        return needReview + fresh
    }

    public func wrongWords(in book: WordBook) -> [WordEntry] {
        book.words.filter { wrongWordIDs.contains($0.id) }
    }

    public mutating func markKnown(wordID: String) {
        masteredWordIDs.insert(wordID)
        reviewWordIDs.remove(wordID)
    }

    public mutating func markAgain(wordID: String) {
        masteredWordIDs.remove(wordID)
        reviewWordIDs.insert(wordID)
    }

    public mutating func recordQuizOutcome(wordID: String, isCorrect: Bool) {
        if isCorrect {
            wrongWordIDs.remove(wordID)
        } else {
            wrongWordIDs.insert(wordID)
        }
    }
}

public struct WordFlashcardRound: Hashable, Sendable {
    public let bookID: String
    public let words: [WordEntry]
    public private(set) var currentIndex: Int = 0
    public private(set) var isRevealed: Bool = false
    public private(set) var knownWordIDs: Set<String> = []
    public private(set) var againWordIDs: Set<String> = []
    public private(set) var answeredWordIDs: Set<String> = []

    public init(bookID: String, words: [WordEntry]) {
        self.bookID = bookID
        self.words = words
    }

    public var currentWord: WordEntry? {
        guard words.indices.contains(currentIndex) else { return nil }
        return words[currentIndex]
    }

    public var isFinished: Bool {
        words.isEmpty || currentIndex >= words.count
    }

    public var completedCount: Int {
        answeredWordIDs.count
    }

    @discardableResult
    public mutating func focus(wordID: String) -> Bool {
        guard let idx = words.firstIndex(where: { $0.id == wordID }) else { return false }
        currentIndex = idx
        isRevealed = false
        return true
    }

    public var progressFraction: Double {
        guard !words.isEmpty else { return 0 }
        return min(max(Double(answeredWordIDs.count) / Double(words.count), 0), 1)
    }

    public mutating func reveal() {
        guard currentWord != nil else { return }
        isRevealed = true
    }

    @discardableResult
    public mutating func markKnown() -> WordEntry? {
        guard isRevealed, let word = currentWord else { return nil }
        if !answeredWordIDs.contains(word.id) {
            answeredWordIDs.insert(word.id)
            knownWordIDs.insert(word.id)
            againWordIDs.remove(word.id)
        }
        advance()
        return word
    }

    @discardableResult
    public mutating func markAgain() -> WordEntry? {
        guard isRevealed, let word = currentWord else { return nil }
        if !answeredWordIDs.contains(word.id) {
            answeredWordIDs.insert(word.id)
            againWordIDs.insert(word.id)
            knownWordIDs.remove(word.id)
        }
        advance()
        return word
    }

    private mutating func advance() {
        isRevealed = false
        if currentIndex < words.count {
            currentIndex += 1
        }
    }
}

public enum WordQuizKind: String, CaseIterable, Codable, Hashable, Sendable {
    case russianToChinese
    case chineseToRussian
    case listenAndChoose
    case spelling

    public func title(ru: Bool) -> String {
        switch self {
        case .russianToChinese:
            return ru ? "Русский → Китайский" : "看俄选中"
        case .chineseToRussian:
            return ru ? "Китайский → Русский" : "看中选俄"
        case .listenAndChoose:
            return ru ? "Аудирование" : "听音选词"
        case .spelling:
            return ru ? "Правописание" : "拼写练习"
        }
    }

    public func instruction(ru: Bool) -> String {
        switch self {
        case .russianToChinese:
            return ru ? "Выберите точный перевод слова" : "请选择该俄语单词对应的中文释义"
        case .chineseToRussian:
            return ru ? "Выберите подходящее русское слово" : "请选择与中文释义对应的俄语单词"
        case .listenAndChoose:
            return ru ? "Прослушайте слово и выберите правильный вариант" : "点击听发音，选出听到的俄语单词"
        case .spelling:
            return ru ? "Введите русское слово (учитывайте букву «ё»)" : "输入对应俄语原形（忽略重音与大小写，需区分 ё 与 е）"
        }
    }
}

public struct WordQuizOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let secondaryLabel: String?

    public init(id: String, label: String, secondaryLabel: String? = nil) {
        self.id = id
        self.label = label
        self.secondaryLabel = secondaryLabel
    }
}

public struct WordQuizQuestion: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: WordQuizKind
    public let targetWord: WordEntry
    public let promptPrimary: String
    public let promptSecondary: String?
    public let audioText: String?
    public let options: [WordQuizOption]
    public let correctOptionID: String?

    public init(
        id: String,
        kind: WordQuizKind,
        targetWord: WordEntry,
        promptPrimary: String,
        promptSecondary: String? = nil,
        audioText: String? = nil,
        options: [WordQuizOption] = [],
        correctOptionID: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.targetWord = targetWord
        self.promptPrimary = promptPrimary
        self.promptSecondary = promptSecondary
        self.audioText = audioText
        self.options = options
        self.correctOptionID = correctOptionID
    }

    public var isChoiceQuestion: Bool {
        kind != .spelling
    }

    public var correctOption: WordQuizOption? {
        guard let correctOptionID else { return nil }
        return options.first(where: { $0.id == correctOptionID })
    }
}

public struct WordQuizAnswerRecord: Identifiable, Hashable, Sendable {
    public let id: String
    public let question: WordQuizQuestion
    public let selectedOptionID: String?
    public let typedAnswer: String?
    public let isCorrect: Bool

    public init(
        question: WordQuizQuestion,
        selectedOptionID: String? = nil,
        typedAnswer: String? = nil,
        isCorrect: Bool
    ) {
        self.id = question.id
        self.question = question
        self.selectedOptionID = selectedOptionID
        self.typedAnswer = typedAnswer
        self.isCorrect = isCorrect
    }

    public var userDisplayAnswer: String {
        if let typedAnswer {
            let trimmed = typedAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "—" : trimmed
        }
        if let selectedOptionID,
           let option = question.options.first(where: { $0.id == selectedOptionID }) {
            return option.label
        }
        return "—"
    }

    public var correctDisplayAnswer: String {
        if question.kind == .spelling {
            return question.targetWord.stressed
        }
        return question.correctOption?.label ?? question.targetWord.stressed
    }
}

public struct WordQuizSummary: Hashable, Sendable {
    public let totalCount: Int
    public let correctCount: Int
    public let records: [WordQuizAnswerRecord]

    public var wrongRecords: [WordQuizAnswerRecord] {
        records.filter { !$0.isCorrect }
    }

    public var wrongWords: [WordEntry] {
        var seen = Set<String>()
        var result: [WordEntry] = []
        for record in wrongRecords {
            if seen.insert(record.question.targetWord.id).inserted {
                result.append(record.question.targetWord)
            }
        }
        return result
    }

    public var accuracy: Double {
        guard totalCount > 0 else { return 0 }
        return Double(correctCount) / Double(totalCount)
    }

    public var accuracyPercentage: Int {
        Int((accuracy * 100).rounded())
    }

    public init(totalCount: Int, correctCount: Int, records: [WordQuizAnswerRecord]) {
        self.totalCount = totalCount
        self.correctCount = correctCount
        self.records = records
    }
}

public struct WordQuizSession: Hashable, Sendable {
    public private(set) var questions: [WordQuizQuestion]
    public private(set) var currentIndex: Int = 0
    public private(set) var records: [WordQuizAnswerRecord] = []

    public init(questions: [WordQuizQuestion]) {
        self.questions = questions
    }

    public var currentQuestion: WordQuizQuestion? {
        guard questions.indices.contains(currentIndex) else { return nil }
        return questions[currentIndex]
    }

    public var currentAnswerRecord: WordQuizAnswerRecord? {
        guard let question = currentQuestion else { return nil }
        return records.first(where: { $0.question.id == question.id })
    }

    public var isCurrentQuestionAnswered: Bool {
        currentAnswerRecord != nil
    }

    public var isFinished: Bool {
        questions.isEmpty || (records.count >= questions.count && currentIndex >= questions.count)
    }

    public var progressFraction: Double {
        guard !questions.isEmpty else { return 0 }
        return min(max(Double(records.count) / Double(questions.count), 0), 1)
    }

    public var correctCount: Int {
        records.filter(\.isCorrect).count
    }

    public var summary: WordQuizSummary {
        WordQuizSummary(
            totalCount: questions.count,
            correctCount: correctCount,
            records: records
        )
    }

    @discardableResult
    public mutating func submitChoice(optionID: String) -> WordQuizAnswerRecord? {
        guard let question = currentQuestion, question.isChoiceQuestion else { return nil }
        if let existing = records.first(where: { $0.question.id == question.id }) {
            return existing
        }
        guard question.options.contains(where: { $0.id == optionID }) else {
            return nil
        }
        let isCorrect = (optionID == question.correctOptionID)
        let record = WordQuizAnswerRecord(
            question: question,
            selectedOptionID: optionID,
            isCorrect: isCorrect
        )
        records.append(record)
        return record
    }

    @discardableResult
    public mutating func submitSpelling(_ input: String) -> WordQuizAnswerRecord? {
        guard let question = currentQuestion, question.kind == .spelling else { return nil }
        if let existing = records.first(where: { $0.question.id == question.id }) {
            return existing
        }
        let isCorrect = WordBookShelfHelper.isSpellingMatch(
            input: input,
            expectedLemma: question.targetWord.lemma
        )
        let record = WordQuizAnswerRecord(
            question: question,
            typedAnswer: input,
            isCorrect: isCorrect
        )
        records.append(record)
        return record
    }

    public mutating func advance() {
        guard isCurrentQuestionAnswered else { return }
        currentIndex += 1
    }

    @discardableResult
    public mutating func replaceCurrentAudioQuestionWithoutPenalty(
        from allWords: [WordEntry],
        ru: Bool = false
    ) -> Bool {
        var rng = SystemRandomNumberGenerator()
        return replaceCurrentAudioQuestionWithoutPenalty(from: allWords, ru: ru, using: &rng)
    }

    @discardableResult
    public mutating func replaceCurrentAudioQuestionWithoutPenalty<R: RandomNumberGenerator>(
        from allWords: [WordEntry],
        ru: Bool = false,
        using rng: inout R
    ) -> Bool {
        guard let question = currentQuestion,
              question.kind == .listenAndChoose,
              !isCurrentQuestionAnswered else {
            return false
        }
        let replacement = WordQuizEngine.buildQuestion(
            index: currentIndex,
            kind: .russianToChinese,
            target: question.targetWord,
            allWords: allWords,
            ru: ru,
            using: &rng
        )
        questions[currentIndex] = replacement
        return true
    }
}

public enum WordQuizEngine {
    public static func generateSession(
        from allWords: [WordEntry],
        focusWords: [WordEntry]? = nil,
        questionCount: Int = 10,
        ru: Bool = false
    ) -> WordQuizSession {
        var rng = SystemRandomNumberGenerator()
        return generateSession(
            from: allWords,
            focusWords: focusWords,
            questionCount: questionCount,
            ru: ru,
            using: &rng
        )
    }

    public static func generateSession<R: RandomNumberGenerator>(
        from allWords: [WordEntry],
        focusWords: [WordEntry]? = nil,
        questionCount: Int = 10,
        ru: Bool = false,
        using rng: inout R
    ) -> WordQuizSession {
        let questions = generateQuestions(
            from: allWords,
            focusWords: focusWords,
            count: questionCount,
            ru: ru,
            using: &rng
        )
        return WordQuizSession(questions: questions)
    }

    public static func generateQuestions<R: RandomNumberGenerator>(
        from allWords: [WordEntry],
        focusWords: [WordEntry]? = nil,
        count: Int = 10,
        ru: Bool = false,
        using rng: inout R
    ) -> [WordQuizQuestion] {
        guard !allWords.isEmpty, count > 0 else { return [] }

        let targetSource = (focusWords?.isEmpty == false) ? (focusWords ?? allWords) : allWords
        let actualCount = min(count, targetSource.count)
        let selectedTargets = Array(targetSource.shuffled(using: &rng).prefix(actualCount))
        let kinds = buildKindSchedule(count: actualCount, using: &rng)

        var questions: [WordQuizQuestion] = []
        questions.reserveCapacity(actualCount)

        for (index, target) in selectedTargets.enumerated() {
            let kind = kinds[index]
            let question = buildQuestion(
                index: index,
                kind: kind,
                target: target,
                allWords: allWords,
                ru: ru,
                using: &rng
            )
            questions.append(question)
        }
        return questions
    }

    private static func buildKindSchedule<R: RandomNumberGenerator>(
        count: Int,
        using rng: inout R
    ) -> [WordQuizKind] {
        let allKinds = WordQuizKind.allCases
        var schedule: [WordQuizKind] = []
        schedule.reserveCapacity(count)

        if count >= allKinds.count {
            schedule.append(contentsOf: allKinds)
            while schedule.count < count {
                if let picked = allKinds.randomElement(using: &rng) {
                    schedule.append(picked)
                } else {
                    break
                }
            }
            schedule.shuffle(using: &rng)
        } else {
            schedule = Array(allKinds.shuffled(using: &rng).prefix(count))
        }
        return schedule
    }

    static func buildQuestion<R: RandomNumberGenerator>(
        index: Int,
        kind: WordQuizKind,
        target: WordEntry,
        allWords: [WordEntry],
        ru: Bool,
        using rng: inout R
    ) -> WordQuizQuestion {
        let qID = "wq-\(index + 1)-\(kind.rawValue)-\(target.id)"

        switch kind {
        case .russianToChinese:
            let distractors = uniqueDistractors(
                for: target,
                from: allWords,
                maxCount: 3,
                labelKey: { $0.meaningZh.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() },
                using: &rng
            )
            if distractors.isEmpty {
                return makeSpellingQuestion(id: qID, target: target, ru: ru)
            }
            let options = ([target] + distractors).shuffled(using: &rng).map { word in
                WordQuizOption(id: word.id, label: word.meaningZh, secondaryLabel: word.localizedPos(ru: ru))
            }
            return WordQuizQuestion(
                id: qID,
                kind: .russianToChinese,
                targetWord: target,
                promptPrimary: target.stressed,
                promptSecondary: target.localizedPos(ru: ru),
                audioText: target.lemma,
                options: options,
                correctOptionID: target.id
            )

        case .chineseToRussian:
            let distractors = uniqueDistractors(
                for: target,
                from: allWords,
                maxCount: 3,
                labelKey: { WordBookShelfHelper.normalizeForComparison($0.lemma) },
                using: &rng
            )
            if distractors.isEmpty {
                return makeSpellingQuestion(id: qID, target: target, ru: ru)
            }
            let options = ([target] + distractors).shuffled(using: &rng).map { word in
                WordQuizOption(id: word.id, label: word.stressed, secondaryLabel: nil)
            }
            return WordQuizQuestion(
                id: qID,
                kind: .chineseToRussian,
                targetWord: target,
                promptPrimary: target.meaningZh,
                promptSecondary: target.localizedPos(ru: ru),
                audioText: nil,
                options: options,
                correctOptionID: target.id
            )

        case .listenAndChoose:
            let distractors = uniqueDistractors(
                for: target,
                from: allWords,
                maxCount: 3,
                labelKey: { WordBookShelfHelper.normalizeForComparison($0.lemma) },
                using: &rng
            )
            if distractors.isEmpty {
                return makeSpellingQuestion(id: qID, target: target, ru: ru)
            }
            let options = ([target] + distractors).shuffled(using: &rng).map { word in
                WordQuizOption(id: word.id, label: word.stressed, secondaryLabel: nil)
            }
            return WordQuizQuestion(
                id: qID,
                kind: .listenAndChoose,
                targetWord: target,
                promptPrimary: ru ? "Нажмите, чтобы прослушать" : "点击播放单词发音",
                promptSecondary: nil,
                audioText: target.lemma,
                options: options,
                correctOptionID: target.id
            )

        case .spelling:
            return makeSpellingQuestion(id: qID, target: target, ru: ru)
        }
    }

    private static func makeSpellingQuestion(
        id: String,
        target: WordEntry,
        ru: Bool
    ) -> WordQuizQuestion {
        WordQuizQuestion(
            id: id,
            kind: .spelling,
            targetWord: target,
            promptPrimary: target.meaningZh,
            promptSecondary: target.localizedPos(ru: ru),
            audioText: target.lemma,
            options: [],
            correctOptionID: nil
        )
    }

    private static func uniqueDistractors<R: RandomNumberGenerator>(
        for target: WordEntry,
        from allWords: [WordEntry],
        maxCount: Int,
        labelKey: (WordEntry) -> String,
        using rng: inout R
    ) -> [WordEntry] {
        let targetNormLemma = WordBookShelfHelper.normalizeForComparison(target.lemma)
        let targetMeaning = target.meaningZh.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var usedKeys: Set<String> = [labelKey(target)]
        var usedIDs: Set<String> = [target.id]
        var result: [WordEntry] = []

        for candidate in allWords.shuffled(using: &rng) {
            if result.count >= maxCount { break }
            guard usedIDs.insert(candidate.id).inserted else { continue }
            let candLemma = WordBookShelfHelper.normalizeForComparison(candidate.lemma)
            let candMeaning = candidate.meaningZh.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if candLemma == targetNormLemma || candMeaning == targetMeaning {
                continue
            }
            let key = labelKey(candidate)
            guard usedKeys.insert(key).inserted else { continue }
            result.append(candidate)
        }
        return result
    }
}

public struct WordBooksMemoryState: Hashable, Sendable {
    public private(set) var shelfBookIDs: [String] = []
    public private(set) var activeBookID: String?
    public private(set) var progressByBookID: [String: WordBookProgress] = [:]
    public private(set) var activeFlashcardRoundByBookID: [String: WordFlashcardRound] = [:]
    public var preferredRoundSize: WordRoundSize = .ten

    public init() {}

    public func isInShelf(bookID: String) -> Bool {
        shelfBookIDs.contains(bookID)
    }

    public func progress(for bookID: String) -> WordBookProgress {
        progressByBookID[bookID] ?? WordBookProgress(bookID: bookID)
    }

    public func activeRound(for bookID: String) -> WordFlashcardRound? {
        guard let round = activeFlashcardRoundByBookID[bookID], !round.isFinished else {
            return nil
        }
        return round
    }

    public mutating func addBook(_ bookID: String) {
        if !shelfBookIDs.contains(bookID) {
            shelfBookIDs.append(bookID)
        }
        if activeBookID == nil {
            activeBookID = bookID
        }
    }

    public mutating func selectActiveBook(_ bookID: String) {
        addBook(bookID)
        activeBookID = bookID
    }

    public mutating func removeBook(_ bookID: String) {
        shelfBookIDs.removeAll { $0 == bookID }
        if activeBookID == bookID {
            activeBookID = shelfBookIDs.first
        }
    }

    public mutating func ensureFlashcardRound(
        for book: WordBook,
        roundSize: WordRoundSize? = nil
    ) -> WordFlashcardRound {
        if let existing = activeFlashcardRoundByBookID[book.id], !existing.isFinished {
            return existing
        }
        return startNewFlashcardRound(for: book, roundSize: roundSize ?? preferredRoundSize)
    }

    @discardableResult
    public mutating func ensureFlashcardRound(
        for book: WordBook,
        focusingWordID wordID: String,
        roundSize: WordRoundSize? = nil
    ) -> WordFlashcardRound {
        let size = roundSize ?? preferredRoundSize
        if var existing = activeFlashcardRoundByBookID[book.id], existing.focus(wordID: wordID) {
            activeFlashcardRoundByBookID[book.id] = existing
            return existing
        }
        guard let targetIdx = book.words.firstIndex(where: { $0.id == wordID }) else {
            return ensureFlashcardRound(for: book, roundSize: size)
        }
        let targetWord = book.words[targetIdx]
        let remaining = progress(for: book.id).remainingWords(in: book).filter { $0.id != wordID }
        let fallback = book.words.filter { $0.id != wordID }
        let pool = remaining.isEmpty ? fallback : remaining
        let maxCount = max(1, min(size.rawValue, book.words.count))
        var roundWords = [targetWord] + Array(pool.prefix(maxCount - 1))
        if roundWords.count < maxCount {
            let existingIDs = Set(roundWords.map(\.id))
            for w in fallback where !existingIDs.contains(w.id) && roundWords.count < maxCount {
                roundWords.append(w)
            }
        }
        var round = WordFlashcardRound(bookID: book.id, words: roundWords)
        _ = round.focus(wordID: wordID)
        activeFlashcardRoundByBookID[book.id] = round
        return round
    }

    @discardableResult
    public mutating func startNewFlashcardRound(
        for book: WordBook,
        roundSize: WordRoundSize
    ) -> WordFlashcardRound {
        preferredRoundSize = roundSize
        let currentProgress = progress(for: book.id)
        let remaining = currentProgress.remainingWords(in: book)
        let source = remaining.isEmpty ? book.words : remaining
        let count = min(roundSize.rawValue, source.count)
        let round = WordFlashcardRound(bookID: book.id, words: Array(source.prefix(count)))
        activeFlashcardRoundByBookID[book.id] = round
        return round
    }

    public mutating func updateFlashcardRound(_ round: WordFlashcardRound) {
        activeFlashcardRoundByBookID[round.bookID] = round
    }

    public mutating func markWordKnown(bookID: String, wordID: String) {
        var bookProgress = progress(for: bookID)
        bookProgress.markKnown(wordID: wordID)
        bookProgress.lastWordID = wordID
        progressByBookID[bookID] = bookProgress
    }

    public mutating func markWordAgain(bookID: String, wordID: String) {
        var bookProgress = progress(for: bookID)
        bookProgress.markAgain(wordID: wordID)
        bookProgress.lastWordID = wordID
        progressByBookID[bookID] = bookProgress
    }

    public mutating func recordQuizOutcome(bookID: String, wordID: String, isCorrect: Bool) {
        var bookProgress = progress(for: bookID)
        bookProgress.recordQuizOutcome(wordID: wordID, isCorrect: isCorrect)
        bookProgress.lastWordID = wordID
        progressByBookID[bookID] = bookProgress
    }

    public mutating func mergeExternalProgress(
        bookID: String,
        learnedIDs: [String],
        masteredIDs: [String]
    ) {
        let trimmedBookID = bookID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBookID.isEmpty else { return }
        if !learnedIDs.isEmpty || !masteredIDs.isEmpty {
            addBook(trimmedBookID)
        }
        var current = progress(for: trimmedBookID)
        let masteredSet = Set(masteredIDs.filter { !$0.isEmpty })
        let learnedSet = Set(learnedIDs.filter { !$0.isEmpty })
        for id in masteredSet {
            current.markKnown(wordID: id)
        }
        for id in learnedSet where !current.masteredWordIDs.contains(id) {
            current.markAgain(wordID: id)
        }
        progressByBookID[trimmedBookID] = current
    }

    public static let storageKey = "pangyi.wordbooks.progress.v1"

    public func save(to defaults: UserDefaults = .standard) {
        let snapshot = WordBooksProgressSnapshot(
            shelfBookIDs: shelfBookIDs,
            activeBookID: activeBookID,
            preferredRoundSize: preferredRoundSize,
            progressByBookID: progressByBookID
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    public static func load(from defaults: UserDefaults = .standard) -> WordBooksMemoryState {
        var state = WordBooksMemoryState()
        guard let data = defaults.data(forKey: Self.storageKey),
              let snapshot = try? JSONDecoder().decode(WordBooksProgressSnapshot.self, from: data) else {
            return state
        }
        state.shelfBookIDs = snapshot.shelfBookIDs
        state.activeBookID = snapshot.activeBookID
        state.preferredRoundSize = snapshot.preferredRoundSize
        state.progressByBookID = snapshot.progressByBookID
        return state
    }
}

public struct WordBooksProgressSnapshot: Codable, Equatable, Sendable {
    public let shelfBookIDs: [String]
    public let activeBookID: String?
    public let preferredRoundSize: WordRoundSize
    public let progressByBookID: [String: WordBookProgress]

    public init(
        shelfBookIDs: [String],
        activeBookID: String?,
        preferredRoundSize: WordRoundSize,
        progressByBookID: [String: WordBookProgress]
    ) {
        self.shelfBookIDs = shelfBookIDs
        self.activeBookID = activeBookID
        self.preferredRoundSize = preferredRoundSize
        self.progressByBookID = progressByBookID
    }
}
