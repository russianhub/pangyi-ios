import Foundation

public enum AlphabetQuizKind: String, CaseIterable, Codable, Hashable, Sendable {
    case listenAndChoose
    case caseMatch
    case categoryClassify
    case exampleWordIdentify

    public func title(ru: Bool) -> String {
        switch self {
        case .listenAndChoose:
            return ru ? "Послушай и выбери" : "听音选字母"
        case .caseMatch:
            return ru ? "Пара регистров" : "大小写配对"
        case .categoryClassify:
            return ru ? "Категория буквы" : "元音辅音分类"
        case .exampleWordIdentify:
            return ru ? "Найди букву в слове" : "看例词识别字母"
        }
    }

    public func instruction(ru: Bool) -> String {
        switch self {
        case .listenAndChoose:
            return ru ? "Прослушайте произношение и выберите подходящую букву" : "点击听发音，选出对应的俄语字母"
        case .caseMatch:
            return ru ? "Выберите парную строчную или заглавную букву" : "找出与所示字母对应的大小写形式"
        case .categoryClassify:
            return ru ? "Определите, к какой группе относится буква" : "判断该字母属于元音、辅音还是符号"
        case .exampleWordIdentify:
            return ru ? "Какая из букв встречается в этом слове?" : "下面哪个字母出现在这个例词中？"
        }
    }
}

public struct AlphabetQuizOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let secondaryLabel: String?
    public let category: RussianLetterCategory?

    public init(
        id: String,
        label: String,
        secondaryLabel: String? = nil,
        category: RussianLetterCategory? = nil
    ) {
        self.id = id
        self.label = label
        self.secondaryLabel = secondaryLabel
        self.category = category
    }
}

public struct AlphabetQuizQuestion: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: AlphabetQuizKind
    public let targetLetter: RussianLetter
    public let promptPrimary: String
    public let promptSecondary: String?
    public let audioText: String?
    public let options: [AlphabetQuizOption]
    public let correctOptionID: String
    public let explanationZh: String
    public let explanationRu: String

    public init(
        id: String,
        kind: AlphabetQuizKind,
        targetLetter: RussianLetter,
        promptPrimary: String,
        promptSecondary: String? = nil,
        audioText: String? = nil,
        options: [AlphabetQuizOption],
        correctOptionID: String,
        explanationZh: String,
        explanationRu: String
    ) {
        self.id = id
        self.kind = kind
        self.targetLetter = targetLetter
        self.promptPrimary = promptPrimary
        self.promptSecondary = promptSecondary
        self.audioText = audioText
        self.options = options
        self.correctOptionID = correctOptionID
        self.explanationZh = explanationZh
        self.explanationRu = explanationRu
    }

    public func localizedExplanation(ru: Bool) -> String {
        ru ? explanationRu : explanationZh
    }

    public var correctOption: AlphabetQuizOption? {
        options.first(where: { $0.id == correctOptionID })
    }
}

public struct AlphabetQuizAnswerRecord: Identifiable, Hashable, Sendable {
    public let id: String
    public let question: AlphabetQuizQuestion
    public let selectedOptionID: String
    public let isCorrect: Bool

    public init(
        question: AlphabetQuizQuestion,
        selectedOptionID: String
    ) {
        self.id = question.id
        self.question = question
        self.selectedOptionID = selectedOptionID
        self.isCorrect = (selectedOptionID == question.correctOptionID)
    }

    public var selectedOption: AlphabetQuizOption? {
        question.options.first(where: { $0.id == selectedOptionID })
    }
}

public struct AlphabetQuizSummary: Hashable, Sendable {
    public let totalCount: Int
    public let correctCount: Int
    public let records: [AlphabetQuizAnswerRecord]

    public var wrongRecords: [AlphabetQuizAnswerRecord] {
        records.filter { !$0.isCorrect }
    }

    public var accuracy: Double {
        guard totalCount > 0 else { return 0 }
        return Double(correctCount) / Double(totalCount)
    }

    public var accuracyPercentage: Int {
        Int((accuracy * 100).rounded())
    }

    public init(totalCount: Int, correctCount: Int, records: [AlphabetQuizAnswerRecord]) {
        self.totalCount = totalCount
        self.correctCount = correctCount
        self.records = records
    }
}

public struct AlphabetQuizSession: Hashable, Sendable {
    public let questions: [AlphabetQuizQuestion]
    public private(set) var currentIndex: Int = 0
    public private(set) var records: [AlphabetQuizAnswerRecord] = []

    public init(questions: [AlphabetQuizQuestion]) {
        self.questions = questions
    }

    public var currentQuestion: AlphabetQuizQuestion? {
        guard questions.indices.contains(currentIndex) else { return nil }
        return questions[currentIndex]
    }

    public var currentAnswerRecord: AlphabetQuizAnswerRecord? {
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

    public var summary: AlphabetQuizSummary {
        AlphabetQuizSummary(
            totalCount: questions.count,
            correctCount: correctCount,
            records: records
        )
    }

    @discardableResult
    public mutating func submitAnswer(optionID: String) -> AlphabetQuizAnswerRecord? {
        guard let question = currentQuestion else { return nil }
        if let existing = records.first(where: { $0.question.id == question.id }) {
            return existing
        }
        guard question.options.contains(where: { $0.id == optionID }) else {
            return nil
        }
        let record = AlphabetQuizAnswerRecord(question: question, selectedOptionID: optionID)
        records.append(record)
        return record
    }

    public mutating func advance() {
        guard isCurrentQuestionAnswered else { return }
        currentIndex += 1
    }
}

public enum AlphabetQuizEngine {
    public static let defaultQuestionCount = 10

    public static func generateSession(
        from letters: [RussianLetter],
        focusLetters: [RussianLetter]? = nil,
        questionCount: Int = defaultQuestionCount,
        ru: Bool = false
    ) -> AlphabetQuizSession {
        var rng = SystemRandomNumberGenerator()
        return generateSession(
            from: letters,
            focusLetters: focusLetters,
            questionCount: questionCount,
            ru: ru,
            using: &rng
        )
    }

    public static func generateSession<R: RandomNumberGenerator>(
        from letters: [RussianLetter],
        focusLetters: [RussianLetter]? = nil,
        questionCount: Int = defaultQuestionCount,
        ru: Bool = false,
        using rng: inout R
    ) -> AlphabetQuizSession {
        let questions = generateQuestions(
            from: letters,
            focusLetters: focusLetters,
            count: questionCount,
            ru: ru,
            using: &rng
        )
        return AlphabetQuizSession(questions: questions)
    }

    public static func generateQuestions<R: RandomNumberGenerator>(
        from letters: [RussianLetter],
        focusLetters: [RussianLetter]? = nil,
        count: Int = defaultQuestionCount,
        ru: Bool = false,
        using rng: inout R
    ) -> [AlphabetQuizQuestion] {
        guard !letters.isEmpty, count > 0 else { return [] }

        let targetSource = (focusLetters?.isEmpty == false) ? (focusLetters ?? letters) : letters
        let targetCount = count
        let kinds = buildKindSchedule(count: targetCount, using: &rng)
        var letterPool = targetSource.shuffled(using: &rng)
        var questions: [AlphabetQuizQuestion] = []
        questions.reserveCapacity(targetCount)

        for index in 0..<targetCount {
            if letterPool.isEmpty {
                letterPool = targetSource.shuffled(using: &rng)
            }
            guard let target = letterPool.popLast() else { break }
            let kind = letters.count == 1 ? AlphabetQuizKind.categoryClassify : kinds[index]
            let question = buildQuestion(
                index: index,
                kind: kind,
                target: target,
                allLetters: letters,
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
    ) -> [AlphabetQuizKind] {
        let allKinds = AlphabetQuizKind.allCases
        var schedule: [AlphabetQuizKind] = []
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

    private static func buildQuestion<R: RandomNumberGenerator>(
        index: Int,
        kind: AlphabetQuizKind,
        target: RussianLetter,
        allLetters: [RussianLetter],
        ru: Bool,
        using rng: inout R
    ) -> AlphabetQuizQuestion {
        let qID = "q-\(index + 1)-\(kind.rawValue)-\(target.id)"

        switch kind {
        case .listenAndChoose:
            let distractors = pickDistractors(excluding: target, from: allLetters, count: 3, using: &rng)
            let optionLetters = ([target] + distractors).shuffled(using: &rng)
            let options = optionLetters.map { letter in
                AlphabetQuizOption(
                    id: letter.id,
                    label: letter.displayPair,
                    secondaryLabel: letter.nameRu,
                    category: letter.category
                )
            }
            return AlphabetQuizQuestion(
                id: qID,
                kind: .listenAndChoose,
                targetLetter: target,
                promptPrimary: ru ? "Нажмите, чтобы прослушать" : "点击播放字母发音",
                audioText: target.audioText,
                options: options,
                correctOptionID: target.id,
                explanationZh: "正确答案是 \(target.displayPair)（字母名：\(target.nameRu)，\(target.category.title(ru: false))）。\(target.pronunciationZh)",
                explanationRu: "Правильный ответ: \(target.displayPair) (название: «\(target.nameRu)», \(target.category.title(ru: true).lowercased())). \(target.pronunciationRu)"
            )

        case .caseMatch:
            let askForLowercase = Bool.random(using: &rng)
            let distractors = pickDistractors(excluding: target, from: allLetters, count: 3, using: &rng)
            let optionLetters = ([target] + distractors).shuffled(using: &rng)
            let options = optionLetters.map { letter in
                AlphabetQuizOption(
                    id: letter.id,
                    label: askForLowercase ? letter.lowercase : letter.uppercase,
                    secondaryLabel: nil,
                    category: letter.category
                )
            }
            let promptChar = askForLowercase ? target.uppercase : target.lowercase
            let promptHint = askForLowercase
                ? (ru ? "Найдите строчную букву" : "请选择对应的小写字母")
                : (ru ? "Найдите заглавную букву" : "请选择对应的大写字母")
            return AlphabetQuizQuestion(
                id: qID,
                kind: .caseMatch,
                targetLetter: target,
                promptPrimary: promptChar,
                promptSecondary: promptHint,
                audioText: target.audioText,
                options: options,
                correctOptionID: target.id,
                explanationZh: "大写「\(target.uppercase)」对应小写「\(target.lowercase)」，字母名为 \(target.nameRu)。",
                explanationRu: "Заглавная «\(target.uppercase)» соответствует строчной «\(target.lowercase)» (буква «\(target.nameRu)»)."
            )

        case .categoryClassify:
            let options = RussianLetterCategory.allCases.map { category in
                AlphabetQuizOption(
                    id: category.rawValue,
                    label: category.title(ru: ru),
                    secondaryLabel: nil,
                    category: category
                )
            }
            return AlphabetQuizQuestion(
                id: qID,
                kind: .categoryClassify,
                targetLetter: target,
                promptPrimary: target.displayPair,
                promptSecondary: target.nameRu,
                audioText: target.audioText,
                options: options,
                correctOptionID: target.category.rawValue,
                explanationZh: "\(target.displayPair) 属于\(target.category.title(ru: false))（音值：\(target.ipa)）。\(target.specialNoteZh ?? target.pronunciationZh)",
                explanationRu: "\(target.displayPair) — это \(target.category.title(ru: true).lowercased()) (звук: \(target.ipa)). \(target.specialNoteRu ?? target.pronunciationRu)"
            )

        case .exampleWordIdentify:
            if let example = target.examples.randomElement(using: &rng) {
                let loweredWord = example.word.lowercased()
                let safePool = allLetters.filter { candidate in
                    candidate.id != target.id && !loweredWord.contains(candidate.lowercase)
                }
                guard !safePool.isEmpty, loweredWord.contains(target.lowercase) else {
                    return buildQuestion(index: index, kind: .categoryClassify, target: target,
                                         allLetters: allLetters, ru: ru, using: &rng)
                }
                let distractors = Array(safePool.shuffled(using: &rng).prefix(3))
                let optionLetters = ([target] + distractors).shuffled(using: &rng)
                let options = optionLetters.map { letter in
                    AlphabetQuizOption(
                        id: letter.id,
                        label: letter.displayPair,
                        secondaryLabel: letter.nameRu,
                        category: letter.category
                    )
                }
                return AlphabetQuizQuestion(
                    id: qID,
                    kind: .exampleWordIdentify,
                    targetLetter: target,
                    promptPrimary: example.stressedWord,
                    promptSecondary: "\(example.localizedMeaning(ru: ru))  \(example.transcription)",
                    audioText: example.word,
                    options: options,
                    correctOptionID: target.id,
                    explanationZh: "例词「\(example.stressedWord)」（\(example.meaningZh)）包含字母 \(target.displayPair)（\(target.nameRu)）。",
                    explanationRu: "В слове «\(example.stressedWord)» (\(example.meaningRu)) используется буква \(target.displayPair) («\(target.nameRu)»)."
                )
            } else {
                return buildQuestion(
                    index: index,
                    kind: .categoryClassify,
                    target: target,
                    allLetters: allLetters,
                    ru: ru,
                    using: &rng
                )
            }
        }
    }

    private static func pickDistractors<R: RandomNumberGenerator>(
        excluding target: RussianLetter,
        from letters: [RussianLetter],
        count: Int,
        using rng: inout R
    ) -> [RussianLetter] {
        let candidates = letters.filter { $0.id != target.id }
        return Array(candidates.shuffled(using: &rng).prefix(count))
    }
}


public struct AlphabetListeningQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let target: RussianLetter
    public let options: [RussianLetter]
    public let correctIndex: Int

    public init(id: String, target: RussianLetter, options: [RussianLetter], correctIndex: Int) {
        self.id = id
        self.target = target
        self.options = options
        self.correctIndex = correctIndex
    }
}

public enum AlphabetListeningQuizBuilder {
    public static func buildQuestions(from letters: [RussianLetter], limit: Int = 10) -> [AlphabetListeningQuestion] {
        guard letters.count >= 4 else { return [] }
        let total = min(limit, letters.count)
        let step = max(1, letters.count / total)
        var result: [AlphabetListeningQuestion] = []
        for idx in 0..<total {
            let targetIdx = (idx * step) % letters.count
            let target = letters[targetIdx]
            var distractors: [RussianLetter] = []
            for offset in [1, 3, 7, 11, 17] where distractors.count < 3 {
                let candidate = letters[(targetIdx + offset) % letters.count]
                if candidate.id != target.id && !distractors.contains(where: { $0.id == candidate.id }) {
                    distractors.append(candidate)
                }
            }
            var options = [target] + distractors
            let rot = idx % options.count
            if rot > 0 {
                options = Array(options[rot...]) + Array(options[..<rot])
            }
            let correctIdx = options.firstIndex(where: { $0.id == target.id }) ?? 0
            result.append(AlphabetListeningQuestion(
                id: "alpha-listen-\(target.id)-\(idx)",
                target: target,
                options: options,
                correctIndex: correctIdx
            ))
        }
        return result
    }
}


public enum AlphabetListeningMistakesStore {
    public static let storageKey = "pangyi.alphabet.listening.wrongIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    public static func save(_ letterIDs: [String], defaults: UserDefaults = .standard) {
        var seen = Set<String>()
        let unique = letterIDs.filter { seen.insert($0).inserted }
        defaults.set(unique, forKey: storageKey)
    }

    @discardableResult
    public static func recordWrong(letterID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        list.removeAll { $0 == letterID }
        list.insert(letterID, at: 0)
        save(list, defaults: defaults)
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
