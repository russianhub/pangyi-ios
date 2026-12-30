import Foundation

public enum MorphologyWordKind: String, Codable, CaseIterable, Sendable, Equatable {
    case noun
    case verb
    case adjective
}

public enum MorphologyQuestionKind: String, Codable, CaseIterable, Sendable, Equatable {
    case stress
    case formOrGrammar
}

public enum MorphologyQuestionFilter: String, Codable, CaseIterable, Sendable, Equatable, Identifiable {
    case all
    case stress
    case formOrGrammar

    public var id: String { rawValue }

    public func matches(_ kind: MorphologyQuestionKind) -> Bool {
        switch self {
        case .all:
            return true
        case .stress:
            return kind == .stress
        case .formOrGrammar:
            return kind == .formOrGrammar
        }
    }
}

public struct MorphologyFormRow: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let labelZh: String
    public let labelRu: String
    public let caseNumber: Int?
    public let primaryForm: String
    public let secondaryForm: String?
    public let stressShifted: Bool

    public init(
        id: String,
        labelZh: String,
        labelRu: String,
        caseNumber: Int?,
        primaryForm: String,
        secondaryForm: String?,
        stressShifted: Bool
    ) {
        self.id = id
        self.labelZh = labelZh
        self.labelRu = labelRu
        self.caseNumber = caseNumber
        self.primaryForm = primaryForm
        self.secondaryForm = secondaryForm
        self.stressShifted = stressShifted
    }
}

public struct MorphologyFormGroup: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let rows: [MorphologyFormRow]

    public init(id: String, titleZh: String, titleRu: String, rows: [MorphologyFormRow]) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.rows = rows
    }
}

public struct MorphologyParadigm: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let lemma: String
    public let stressedLemma: String
    public let meaningZh: String
    public let meaningRu: String
    public let kind: MorphologyWordKind
    public let animacyZh: String?
    public let animacyRu: String?
    public let aspectZh: String?
    public let aspectRu: String?
    public let compoundFutureNoteZh: String?
    public let compoundFutureNoteRu: String?
    public let stressPatternZh: String
    public let stressPatternRu: String
    public let usageNoteZh: String
    public let usageNoteRu: String
    public let groups: [MorphologyFormGroup]

    public init(
        id: String,
        lemma: String,
        stressedLemma: String,
        meaningZh: String,
        meaningRu: String,
        kind: MorphologyWordKind,
        animacyZh: String? = nil,
        animacyRu: String? = nil,
        aspectZh: String? = nil,
        aspectRu: String? = nil,
        compoundFutureNoteZh: String? = nil,
        compoundFutureNoteRu: String? = nil,
        stressPatternZh: String,
        stressPatternRu: String,
        usageNoteZh: String,
        usageNoteRu: String,
        groups: [MorphologyFormGroup]
    ) {
        self.id = id
        self.lemma = lemma
        self.stressedLemma = stressedLemma
        self.meaningZh = meaningZh
        self.meaningRu = meaningRu
        self.kind = kind
        self.animacyZh = animacyZh
        self.animacyRu = animacyRu
        self.aspectZh = aspectZh
        self.aspectRu = aspectRu
        self.compoundFutureNoteZh = compoundFutureNoteZh
        self.compoundFutureNoteRu = compoundFutureNoteRu
        self.stressPatternZh = stressPatternZh
        self.stressPatternRu = stressPatternRu
        self.usageNoteZh = usageNoteZh
        self.usageNoteRu = usageNoteRu
        self.groups = groups
    }

    public var allForms: [String] {
        var result: [String] = [stressedLemma]
        for group in groups {
            for row in group.rows {
                result.append(row.primaryForm)
                if let secondary = row.secondaryForm, !secondary.isEmpty {
                    result.append(secondary)
                }
            }
        }
        return result
    }

    public var hasStressShift: Bool {
        groups.contains { group in
            group.rows.contains { $0.stressShifted }
        }
    }
}

public struct MorphologyQuestion: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: MorphologyQuestionKind
    public let sourceCaseID: String?
    public let context: String
    public let promptZh: String
    public let promptRu: String
    public let options: [String]
    public let optionsRu: [String]?
    public let answerIndex: Int
    public let whyZh: String
    public let whyRu: String

    public init(
        id: String,
        kind: MorphologyQuestionKind,
        sourceCaseID: String? = nil,
        context: String,
        promptZh: String,
        promptRu: String,
        options: [String],
        optionsRu: [String]? = nil,
        answerIndex: Int,
        whyZh: String,
        whyRu: String
    ) {
        self.id = id
        self.kind = kind
        self.sourceCaseID = sourceCaseID
        self.context = context
        self.promptZh = promptZh
        self.promptRu = promptRu
        self.options = options
        self.optionsRu = optionsRu
        self.answerIndex = answerIndex
        self.whyZh = whyZh
        self.whyRu = whyRu
    }

    public func localizedOptions(ru: Bool) -> [String] {
        if ru, let optionsRu {
            return optionsRu
        }
        return options
    }

    public func correctOption(ru: Bool) -> String? {
        let list = localizedOptions(ru: ru)
        guard list.indices.contains(answerIndex) else { return nil }
        return list[answerIndex]
    }

    public var correctOption: String? {
        correctOption(ru: false)
    }
}

public enum MorphologyCourseError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedVersion(Int)
    case unsupportedLanguage(String)
    case emptyParadigms
    case duplicateParadigmID(String)
    case incompleteParadigm(id: String, reason: String)
    case missingStressMark(paradigmID: String, form: String)
    case emptyQuestions
    case duplicateQuestionID(String)
    case invalidQuestion(id: String, reason: String)
    case leakedStressInContext(questionID: String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let v):
            return "Unsupported morphology course version: \(v)"
        case .unsupportedLanguage(let lang):
            return "Unsupported morphology course language: \(lang)"
        case .emptyParadigms:
            return "Morphology course contains no paradigms."
        case .duplicateParadigmID(let id):
            return "Duplicate paradigm ID: \(id)"
        case .incompleteParadigm(let id, let reason):
            return "Incomplete paradigm '\(id)': \(reason)"
        case .missingStressMark(let paradigmID, let form):
            return "Multi-syllable form '\(form)' in paradigm '\(paradigmID)' is missing U+0301 or ё."
        case .emptyQuestions:
            return "Morphology course contains no questions."
        case .duplicateQuestionID(let id):
            return "Duplicate question ID: \(id)"
        case .invalidQuestion(let id, let reason):
            return "Invalid question '\(id)': \(reason)"
        case .leakedStressInContext(let questionID):
            return "Stress question '\(questionID)' leaks combining acute accent in context."
        }
    }
}

public struct MorphologyCourse: Codable, Sendable, Equatable {
    private static let acuteAccentScalar: Unicode.Scalar = "\u{0301}"
    private static let russianVowels: Set<Character> = Set("аеёиоуыэюяАЕЁИОУЫЭЮЯ")

    public let version: Int
    public let language: String
    public let paradigms: [MorphologyParadigm]
    public let questions: [MorphologyQuestion]

    public init(
        version: Int,
        language: String,
        paradigms: [MorphologyParadigm],
        questions: [MorphologyQuestion]
    ) {
        self.version = version
        self.language = language
        self.paradigms = paradigms
        self.questions = questions
    }

    public static func decode(from data: Data) throws -> MorphologyCourse {
        let decoder = JSONDecoder()
        let course = try decoder.decode(MorphologyCourse.self, from: data)
        try course.validate()
        return course
    }

    public func validate() throws {
        guard version == 1 else {
            throw MorphologyCourseError.unsupportedVersion(version)
        }
        guard language == "ru" else {
            throw MorphologyCourseError.unsupportedLanguage(language)
        }
        guard !paradigms.isEmpty else {
            throw MorphologyCourseError.emptyParadigms
        }

        var seenParadigmIDs = Set<String>()
        for paradigm in paradigms {
            let trimmedID = paradigm.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedID.isEmpty else {
                throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Empty paradigm ID")
            }
            guard seenParadigmIDs.insert(trimmedID).inserted else {
                throw MorphologyCourseError.duplicateParadigmID(trimmedID)
            }
            guard !paradigm.lemma.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !paradigm.stressedLemma.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !paradigm.meaningZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !paradigm.meaningRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !paradigm.stressPatternZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !paradigm.stressPatternRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !paradigm.usageNoteZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !paradigm.usageNoteRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Missing required bilingual metadata")
            }
            guard !paradigm.groups.isEmpty else {
                throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "No form groups")
            }

            var seenGroupIDs = Set<String>()
            var seenRowIDs = Set<String>()
            for group in paradigm.groups {
                guard seenGroupIDs.insert(group.id).inserted else {
                    throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Duplicate group ID '\(group.id)'")
                }
                guard !group.titleZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !group.titleRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !group.rows.isEmpty else {
                    throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Empty group '\(group.id)'")
                }
                for row in group.rows {
                    guard seenRowIDs.insert(row.id).inserted else {
                        throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Duplicate row ID '\(row.id)'")
                    }
                    guard !row.labelZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                          !row.labelRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                          !row.primaryForm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Incomplete row '\(row.id)'")
                    }
                }
            }

            switch paradigm.kind {
            case .noun:
                guard let animZh = paradigm.animacyZh?.trimmingCharacters(in: .whitespacesAndNewlines), !animZh.isEmpty,
                      let animRu = paradigm.animacyRu?.trimmingCharacters(in: .whitespacesAndNewlines), !animRu.isEmpty else {
                    throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Noun missing animacy labels")
                }
                let caseRows = paradigm.groups.flatMap(\.rows)
                let caseNumbers = caseRows.compactMap(\.caseNumber)
                guard caseRows.count == 6, caseNumbers == [1, 2, 3, 4, 5, 6] else {
                    throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Noun must contain cases 1...6")
                }
                for row in caseRows {
                    guard let plural = row.secondaryForm?.trimmingCharacters(in: .whitespacesAndNewlines), !plural.isEmpty else {
                        throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Noun row '\(row.id)' missing plural form")
                    }
                }
            case .verb:
                guard let aspZh = paradigm.aspectZh?.trimmingCharacters(in: .whitespacesAndNewlines), !aspZh.isEmpty,
                      let aspRu = paradigm.aspectRu?.trimmingCharacters(in: .whitespacesAndNewlines), !aspRu.isEmpty else {
                    throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Verb missing aspect labels")
                }
                guard paradigm.groups.count >= 3 else {
                    throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Verb must have tense, past, and imperative groups")
                }
                guard paradigm.groups[0].rows.count == 6,
                      paradigm.groups[1].rows.count == 4,
                      paradigm.groups[2].rows.count == 2 else {
                    throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Verb group row counts must be 6 / 4 / 2")
                }
            case .adjective:
                guard paradigm.groups.count >= 3 else {
                    throw MorphologyCourseError.incompleteParadigm(id: paradigm.id, reason: "Adjective must have at least 3 form groups")
                }
            }

            for form in paradigm.allForms {
                guard Self.hasValidStressMarking(in: form) else {
                    throw MorphologyCourseError.missingStressMark(paradigmID: paradigm.id, form: form)
                }
            }
        }

        guard !questions.isEmpty else {
            throw MorphologyCourseError.emptyQuestions
        }

        var seenQuestionIDs = Set<String>()
        for question in questions {
            let trimmedID = question.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedID.isEmpty else {
                throw MorphologyCourseError.invalidQuestion(id: question.id, reason: "Empty question ID")
            }
            guard seenQuestionIDs.insert(trimmedID).inserted else {
                throw MorphologyCourseError.duplicateQuestionID(trimmedID)
            }
            guard !question.context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !question.promptZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !question.promptRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !question.whyZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !question.whyRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MorphologyCourseError.invalidQuestion(id: question.id, reason: "Missing required text fields")
            }

            // Preserve U+0301 stress marks when deduplicating options so homographs with different stress are distinct.
            try Self.validateOptions(question.options, expectedCount: 3, questionID: question.id, fieldName: "options")
            if let optionsRu = question.optionsRu {
                try Self.validateOptions(optionsRu, expectedCount: question.options.count, questionID: question.id, fieldName: "optionsRu")
            }

            guard question.options.indices.contains(question.answerIndex) else {
                throw MorphologyCourseError.invalidQuestion(id: question.id, reason: "answerIndex out of bounds")
            }
            if question.kind == .stress, question.context.unicodeScalars.contains(Self.acuteAccentScalar) {
                throw MorphologyCourseError.leakedStressInContext(questionID: question.id)
            }
        }
    }

    private static func validateOptions(
        _ options: [String],
        expectedCount: Int,
        questionID: String,
        fieldName: String
    ) throws {
        guard options.count == expectedCount else {
            throw MorphologyCourseError.invalidQuestion(
                id: questionID,
                reason: "\(fieldName) must have exactly \(expectedCount) options"
            )
        }
        let trimmed = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard trimmed.allSatisfy({ !$0.isEmpty }) else {
            throw MorphologyCourseError.invalidQuestion(
                id: questionID,
                reason: "\(fieldName) contains an empty option"
            )
        }
        guard Set(trimmed).count == expectedCount else {
            throw MorphologyCourseError.invalidQuestion(
                id: questionID,
                reason: "\(fieldName) options must be distinct"
            )
        }
    }

    public static func hasValidStressMarking(in text: String) -> Bool {
        let tokens = text.split { $0.isWhitespace || $0 == "/" || $0 == "," || $0 == "—" || $0 == "-" }
        for rawToken in tokens {
            let token = String(rawToken)
            let stripped = RussianTextProcessor.stripAcuteAccents(from: token)
            let vowelCount = stripped.reduce(0) { count, ch in
                count + (russianVowels.contains(ch) ? 1 : 0)
            }
            if vowelCount >= 2 {
                let hasAcute = token.unicodeScalars.contains(acuteAccentScalar)
                let hasYo = stripped.contains("ё") || stripped.contains("Ё")
                if !hasAcute && !hasYo {
                    return false
                }
            }
        }
        return true
    }

    public func paradigm(withID id: String) -> MorphologyParadigm? {
        paradigms.first { $0.id == id }
    }

    public func question(withID id: String) -> MorphologyQuestion? {
        questions.first { $0.id == id }
    }

    public func questions(matching filter: MorphologyQuestionFilter) -> [MorphologyQuestion] {
        questions.filter { filter.matches($0.kind) }
    }

    public func searchParadigms(query: String, kind: MorphologyWordKind? = nil) -> [MorphologyParadigm] {
        let baseList: [MorphologyParadigm]
        if let kind {
            baseList = paradigms.filter { $0.kind == kind }
        } else {
            baseList = paradigms
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return baseList
        }

        let strippedQuery = Self.normalizedSearchText(trimmed)
        let foldedYoQuery = Self.foldYo(strippedQuery)
        let normalizedRussianQuery = RussianTextProcessor.normalizeRussianWord(trimmed)
        let queryHasExplicitYo = strippedQuery.contains("ё")

        return baseList.filter { paradigm in
            Self.paradigmMatches(
                paradigm,
                strippedQuery: strippedQuery,
                foldedYoQuery: foldedYoQuery,
                normalizedRussianQuery: normalizedRussianQuery,
                queryHasExplicitYo: queryHasExplicitYo
            )
        }
    }

    public static func normalizedSearchText(_ text: String) -> String {
        RussianTextProcessor.stripAcuteAccents(from: text)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func foldYo(_ text: String) -> String {
        text.replacingOccurrences(of: "ё", with: "е")
    }

    private static func paradigmMatches(
        _ paradigm: MorphologyParadigm,
        strippedQuery: String,
        foldedYoQuery: String,
        normalizedRussianQuery: String,
        queryHasExplicitYo: Bool
    ) -> Bool {
        var candidates: [String] = [
            paradigm.lemma,
            paradigm.stressedLemma,
            paradigm.meaningZh,
            paradigm.meaningRu,
        ]
        for group in paradigm.groups {
            for row in group.rows {
                candidates.append(row.primaryForm)
                if let secondary = row.secondaryForm {
                    candidates.append(secondary)
                }
            }
        }

        for candidate in candidates {
            let normText = normalizedSearchText(candidate)
            if normText.contains(strippedQuery) {
                return true
            }
            if !queryHasExplicitYo && foldYo(normText).contains(foldedYoQuery) {
                return true
            }
            if !normalizedRussianQuery.isEmpty {
                let normWord = RussianTextProcessor.normalizeRussianWord(candidate)
                if !normWord.isEmpty && (normWord == normalizedRussianQuery || normWord.contains(normalizedRussianQuery)) {
                    return true
                }
            }
        }
        return false
    }
}

public struct MorphologyDisplayOption: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let canonicalIndex: Int
    public let text: String

    public init(id: String, canonicalIndex: Int, text: String) {
        self.id = id
        self.canonicalIndex = canonicalIndex
        self.text = text
    }
}

public struct MorphologyAnswerRecord: Codable, Sendable, Equatable {
    public let questionID: String
    public let selectedIndex: Int
    public let selectedOptionID: String?
    public let isCorrect: Bool

    public init(questionID: String, selectedIndex: Int, isCorrect: Bool, selectedOptionID: String? = nil) {
        self.questionID = questionID
        self.selectedIndex = selectedIndex
        self.selectedOptionID = selectedOptionID ?? "\(questionID)#opt-\(selectedIndex)"
        self.isCorrect = isCorrect
    }
}

public struct MorphologyPracticeRound: Codable, Equatable, Sendable {
    public let filter: MorphologyQuestionFilter
    public let questionIDs: [String]
    public private(set) var currentIndex: Int
    public private(set) var answersByQuestionID: [String: MorphologyAnswerRecord]
    public private(set) var isCompleted: Bool
    public let isWrongOnlyRetry: Bool
    public let roundSeed: UInt64

    public init(
        filter: MorphologyQuestionFilter,
        questionIDs: [String],
        currentIndex: Int = 0,
        answersByQuestionID: [String: MorphologyAnswerRecord] = [:],
        isCompleted: Bool = false,
        isWrongOnlyRetry: Bool = false,
        roundSeed: UInt64? = nil
    ) {
        self.filter = filter
        self.questionIDs = questionIDs
        self.currentIndex = min(max(0, currentIndex), max(0, questionIDs.count - 1))
        self.answersByQuestionID = answersByQuestionID
        self.isCompleted = isCompleted || questionIDs.isEmpty
        self.isWrongOnlyRetry = isWrongOnlyRetry
        self.roundSeed = roundSeed ?? UInt64.random(in: 1...UInt64.max)
    }

    public static func makeRound(
        from course: MorphologyCourse,
        filter: MorphologyQuestionFilter = .all,
        limit: Int = 10,
        seed: UInt64? = nil
    ) -> MorphologyPracticeRound {
        let clampedLimit = max(1, limit)
        let selectedIDs: [String]

        let resolvedSeed = seed ?? UInt64.random(in: 1...UInt64.max)
        if filter == .all {
            let stressPool = course.questions(matching: .stress).map(\.id)
            let formPool = course.questions(matching: .formOrGrammar).map(\.id)
            var generator = SeededRandomNumberGenerator(seed: resolvedSeed)
            let shuffledStress = stressPool.shuffled(using: &generator)
            let shuffledForm = formPool.shuffled(using: &generator)

            let half = clampedLimit / 2
            var combined: [String] = []
            combined.append(contentsOf: shuffledStress.prefix(half))
            combined.append(contentsOf: shuffledForm.prefix(clampedLimit - combined.count))

            if combined.count < clampedLimit {
                let used = Set(combined)
                let remainder = (shuffledStress + shuffledForm).filter { !used.contains($0) }
                combined.append(contentsOf: remainder.prefix(clampedLimit - combined.count))
            }
            selectedIDs = combined.shuffled(using: &generator)
        } else {
            let pool = course.questions(matching: filter).map(\.id)
            var generator = SeededRandomNumberGenerator(seed: resolvedSeed)
            selectedIDs = Array(pool.shuffled(using: &generator).prefix(clampedLimit))
        }

        return MorphologyPracticeRound(
            filter: filter,
            questionIDs: selectedIDs,
            currentIndex: 0,
            answersByQuestionID: [:],
            isCompleted: selectedIDs.isEmpty,
            isWrongOnlyRetry: false,
            roundSeed: resolvedSeed
        )
    }

    public var totalCount: Int {
        questionIDs.count
    }

    public var currentQuestionID: String? {
        guard !isCompleted, questionIDs.indices.contains(currentIndex) else { return nil }
        return questionIDs[currentIndex]
    }

    public func currentQuestion(in course: MorphologyCourse) -> MorphologyQuestion? {
        guard let id = currentQuestionID else { return nil }
        return course.question(withID: id)
    }

    public var currentAnswer: MorphologyAnswerRecord? {
        guard let id = currentQuestionID else { return nil }
        return answersByQuestionID[id]
    }

    public var canAdvance: Bool {
        !isCompleted && currentAnswer != nil
    }

    public var answeredCount: Int {
        questionIDs.reduce(0) { partial, id in
            partial + (answersByQuestionID[id] != nil ? 1 : 0)
        }
    }

    public var correctCount: Int {
        questionIDs.reduce(0) { partial, id in
            partial + ((answersByQuestionID[id]?.isCorrect == true) ? 1 : 0)
        }
    }

    public var wrongQuestionIDs: [String] {
        questionIDs.filter { id in
            answersByQuestionID[id]?.isCorrect == false
        }
    }

    public var accuracy: Double {
        guard totalCount > 0 else { return 0 }
        return Double(correctCount) / Double(totalCount)
    }

    public static func stableOptionID(questionID: String, canonicalIndex: Int) -> String {
        "\(questionID)#opt-\(canonicalIndex)"
    }

    public func correctOptionID(for question: MorphologyQuestion) -> String {
        Self.stableOptionID(questionID: question.id, canonicalIndex: question.answerIndex)
    }

    /// Deterministic per-round, per-question option permutation so option order is independent across rounds
    /// yet stays 100% stable across redraw, rotation, backgrounding, and resume within the same round.
    public func optionOrder(for question: MorphologyQuestion) -> [Int] {
        let count = question.options.count
        guard count > 1 else { return Array(0..<count) }
        var fnv: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in question.id.utf8 {
            fnv ^= UInt64(byte)
            fnv = fnv &* 0x0000_0100_0000_01b3
        }
        let combinedSeed = roundSeed ^ fnv ^ 0x517c_c1b7_2722_0a95
        var generator = SeededRandomNumberGenerator(seed: combinedSeed == 0 ? 1 : combinedSeed)
        return Array(0..<count).shuffled(using: &generator)
    }

    public func displayOptions(for question: MorphologyQuestion, ru: Bool) -> [MorphologyDisplayOption] {
        let localized = question.localizedOptions(ru: ru)
        return optionOrder(for: question).compactMap { canonicalIdx in
            guard localized.indices.contains(canonicalIdx) else { return nil }
            return MorphologyDisplayOption(
                id: Self.stableOptionID(questionID: question.id, canonicalIndex: canonicalIdx),
                canonicalIndex: canonicalIdx,
                text: localized[canonicalIdx]
            )
        }
    }

    @discardableResult
    public mutating func submitOption(id optionID: String, in course: MorphologyCourse) -> Bool {
        guard !isCompleted,
              let question = currentQuestion(in: course),
              answersByQuestionID[question.id] == nil else {
            return false
        }
        guard let matched = displayOptions(for: question, ru: false).first(where: { $0.id == optionID }) else {
            return false
        }
        let isCorrect = (matched.id == correctOptionID(for: question))
        let record = MorphologyAnswerRecord(
            questionID: question.id,
            selectedIndex: matched.canonicalIndex,
            isCorrect: isCorrect,
            selectedOptionID: matched.id
        )
        answersByQuestionID[question.id] = record
        return true
    }

    @discardableResult
    public mutating func submitAnswer(_ optionIndex: Int, in course: MorphologyCourse) -> Bool {
        guard !isCompleted,
              let question = currentQuestion(in: course),
              question.options.indices.contains(optionIndex),
              answersByQuestionID[question.id] == nil else {
            return false
        }
        let record = MorphologyAnswerRecord(
            questionID: question.id,
            selectedIndex: optionIndex,
            isCorrect: optionIndex == question.answerIndex
        )
        answersByQuestionID[question.id] = record
        return true
    }

    @discardableResult
    public mutating func advance() -> Bool {
        guard canAdvance else {
            return false
        }
        if currentIndex + 1 < questionIDs.count {
            currentIndex += 1
        } else {
            isCompleted = true
        }
        return true
    }

    public func makeWrongOnlyRetryRound(seed: UInt64? = nil) -> MorphologyPracticeRound? {
        let wrongIDs = wrongQuestionIDs
        guard !wrongIDs.isEmpty else { return nil }
        let nextSeed = seed ?? (roundSeed &+ 0x9E37_79B9_7F4A_7C15)
        return MorphologyPracticeRound(
            filter: filter,
            questionIDs: wrongIDs,
            currentIndex: 0,
            answersByQuestionID: [:],
            isCompleted: false,
            isWrongOnlyRetry: true,
            roundSeed: nextSeed == 0 ? 1 : nextSeed
        )
    }
}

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


// MARK: - Device-Only Morphology Progress & Stress Mistakes Persistence

public struct MorphologyProgressSnapshot: Codable, Equatable, Sendable {
    public var lastParadigmID: String?
    public var answeredQuestionIDs: Set<String>
    public var wrongQuestionIDs: Set<String>
    public var wrongStressItemIDs: Set<String>

    public init(
        lastParadigmID: String? = nil,
        answeredQuestionIDs: Set<String> = [],
        wrongQuestionIDs: Set<String> = [],
        wrongStressItemIDs: Set<String> = []
    ) {
        self.lastParadigmID = lastParadigmID
        self.answeredQuestionIDs = answeredQuestionIDs
        self.wrongQuestionIDs = wrongQuestionIDs
        self.wrongStressItemIDs = wrongStressItemIDs
    }
}

public enum MorphologyProgressStore {
    public static let storageKey = "pangyi.morphology.progress.v1"
    public static let activeRoundKey = "pangyi.morphology.activeRound.v1"

    public static func loadActiveRound(defaults: UserDefaults = .standard) -> MorphologyPracticeRound? {
        guard let data = defaults.data(forKey: activeRoundKey) else { return nil }
        return try? JSONDecoder().decode(MorphologyPracticeRound.self, from: data)
    }

    public static func saveActiveRound(_ round: MorphologyPracticeRound?, defaults: UserDefaults = .standard) {
        if let round, let data = try? JSONEncoder().encode(round) {
            defaults.set(data, forKey: activeRoundKey)
        } else {
            defaults.removeObject(forKey: activeRoundKey)
        }
    }

    public static func load(defaults: UserDefaults = .standard) -> MorphologyProgressSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let snap = try? JSONDecoder().decode(MorphologyProgressSnapshot.self, from: data) else {
            return MorphologyProgressSnapshot()
        }
        return snap
    }

    public static func save(_ snapshot: MorphologyProgressSnapshot, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: storageKey)
        }
    }

    public static func saveLastParadigmID(_ id: String, defaults: UserDefaults = .standard) {
        var snap = load(defaults: defaults)
        snap.lastParadigmID = id
        save(snap, defaults: defaults)
    }

    @discardableResult
    public static func recordAnswer(
        questionID: String,
        isCorrect: Bool,
        isStress: Bool,
        stressTargetID: String? = nil,
        defaults: UserDefaults = .standard
    ) -> MorphologyProgressSnapshot {
        var snap = load(defaults: defaults)
        snap.answeredQuestionIDs.insert(questionID)
        if isCorrect {
            snap.wrongQuestionIDs.remove(questionID)
            if isStress {
                snap.wrongStressItemIDs.remove(stressTargetID ?? questionID)
            }
        } else {
            snap.wrongQuestionIDs.insert(questionID)
            if isStress {
                snap.wrongStressItemIDs.insert(stressTargetID ?? questionID)
            }
        }
        save(snap, defaults: defaults)
        return snap
    }
}

// MARK: - Case Declension Quiz (8 MCQs from existing noun paradigms) & Verb Motion Quiz (6 MCQs)

public struct CaseDeclensionQuizQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let paradigmID: String
    public let lemma: String
    public let stressedLemma: String
    public let meaningZh: String
    public let caseLabelZh: String
    public let caseLabelRu: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        paradigmID: String,
        lemma: String,
        stressedLemma: String,
        meaningZh: String,
        caseLabelZh: String,
        caseLabelRu: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.paradigmID = paradigmID
        self.lemma = lemma
        self.stressedLemma = stressedLemma
        self.meaningZh = meaningZh
        self.caseLabelZh = caseLabelZh
        self.caseLabelRu = caseLabelRu
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public enum CaseDeclensionQuizBuilder {
    public static func buildQuestions(from paradigms: [MorphologyParadigm], limit: Int = 8) -> [CaseDeclensionQuizQuestion] {
        let nouns = paradigms.filter { $0.kind == .noun }
        guard !nouns.isEmpty else { return [] }

        var candidates: [(MorphologyParadigm, MorphologyFormRow, [String])] = []
        for noun in nouns {
            let rows = noun.groups.flatMap(\.rows).filter { ($0.caseNumber ?? 0) >= 2 && ($0.caseNumber ?? 0) <= 6 }
            let allForms = Array(Set(noun.groups.flatMap(\.rows).map(\.primaryForm))).sorted()
            for row in rows {
                candidates.append((noun, row, allForms))
            }
        }
        guard !candidates.isEmpty else { return [] }

        // Pick deterministic spread across nouns (up to `limit`, default 8)
        var picked: [(MorphologyParadigm, MorphologyFormRow, [String])] = []
        let targetCount = min(limit, candidates.count)
        let strideStep = max(1, candidates.count / max(1, targetCount))
        var idx = 0
        var usedIDs: Set<String> = []
        while picked.count < targetCount && idx < candidates.count {
            let item = candidates[idx]
            let qid = "case-quiz-\(item.0.id)-\(item.1.id)"
            if !usedIDs.contains(qid) {
                usedIDs.insert(qid)
                picked.append(item)
            }
            idx += strideStep
        }
        for item in candidates where picked.count < targetCount {
            let qid = "case-quiz-\(item.0.id)-\(item.1.id)"
            if !usedIDs.contains(qid) {
                usedIDs.insert(qid)
                picked.append(item)
            }
        }

        let globalPool = Array(Set(nouns.flatMap { $0.groups.flatMap(\.rows).map(\.primaryForm) })).sorted()
        return picked.enumerated().map { i, item in
            let (noun, row, ownForms) = item
            let correct = row.primaryForm
            var distractors = ownForms.filter { $0 != correct }
            if distractors.count < 3 {
                for f in globalPool where f != correct && !distractors.contains(f) {
                    distractors.append(f)
                    if distractors.count == 3 { break }
                }
            }
            var opts = Array(distractors.prefix(3))
            let insertAt = i % (opts.count + 1)
            opts.insert(correct, at: insertAt)
            return CaseDeclensionQuizQuestion(
                id: "case-quiz-\(noun.id)-\(row.id)",
                paradigmID: noun.id,
                lemma: noun.lemma,
                stressedLemma: noun.stressedLemma,
                meaningZh: noun.meaningZh,
                caseLabelZh: row.labelZh,
                caseLabelRu: row.labelRu,
                options: opts,
                correctIndex: insertAt,
                explanationZh: "名词 \(noun.stressedLemma)（\(noun.meaningZh)）的\(row.labelZh)单数词形为 \(correct)。"
            )
        }
    }
}

public enum CaseDeclensionWrongStore {
    public static let storageKey = "pangyi.morphology.caseQuiz.wrongIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    @discardableResult
    public static func recordWrong(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        if !list.contains(questionID) {
            list.append(questionID)
            defaults.set(list, forKey: storageKey)
        }
        return list
    }

    @discardableResult
    public static func remove(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        list.removeAll { $0 == questionID }
        defaults.set(list, forKey: storageKey)
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

public struct VerbMotionQuizQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let paradigmID: String
    public let promptZh: String
    public let promptRu: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        paradigmID: String,
        promptZh: String,
        promptRu: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.paradigmID = paradigmID
        self.promptZh = promptZh
        self.promptRu = promptRu
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public enum VerbMotionQuizBuilder {
    public static func buildQuestions(from paradigms: [MorphologyParadigm], limit: Int = 6) -> [VerbMotionQuizQuestion] {
        let byID = Dictionary(paradigms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let opts = ["定向单次运动动词", "不定向/往返多次运动动词"]
        let specs: [(id: String, paradigmID: String, formRu: String, isDirected: Bool, note: String)] = [
            ("vm-1-idti-directed", "idti-directed", "идти́（现在时 иду́ / идёшь）", true, "идти́ 表示朝单一方向正在进行的单次步行，属于定向单次运动动词。"),
            ("vm-2-khodit", "khodit", "ходи́ть（现在时 хожу́ / хо́дишь）", false, "ходи́ть 表示经常、往返或多方向步行，属于不定向运动动词。"),
            ("vm-3-yekhat", "yekhat", "е́хать（现在时 е́ду / е́дешь）", true, "е́хать 表示乘车朝单一方向进行的单次移动，属于定向单次运动动词。"),
            ("vm-4-yezdit", "yezdit", "е́здить（现在时 е́зжу / е́здишь）", false, "е́здить 表示经常或往返乘车出行，属于不定向运动动词。"),
            ("vm-5-idti-past", "idti", "шёл / шла（来自 идти́）", true, "шёл / шла 是定向动词 идти́ 的过去时，强调单次定向步行过程。"),
            ("vm-6-khodit-past", "khodit", "ходи́л / ходи́ла（来自 ходи́ть）", false, "ходи́л / ходи́ла 是不定向动词 ходи́ть 的过去时，常表示往返去过某地。")
        ]
        var result: [VerbMotionQuizQuestion] = []
        for s in specs.prefix(limit) {
            let p = byID[s.paradigmID] ?? byID["idti"]
            let pid = p?.id ?? s.paradigmID
            result.append(
                VerbMotionQuizQuestion(
                    id: s.id,
                    paradigmID: pid,
                    promptZh: "动词词形「\(s.formRu)」属于哪一类运动动词？",
                    promptRu: "К какой группе глаголов движения относится форма «\(s.formRu)»?",
                    options: opts,
                    correctIndex: s.isDirected ? 0 : 1,
                    explanationZh: s.note
                )
            )
        }
        return result
    }
}

public enum VerbMotionWrongStore {
    public static let storageKey = "pangyi.morphology.verbMotionQuiz.wrongIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    @discardableResult
    public static func recordWrong(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        if !list.contains(questionID) {
            list.append(questionID)
            defaults.set(list, forKey: storageKey)
        }
        return list
    }

    @discardableResult
    public static func remove(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        list.removeAll { $0 == questionID }
        defaults.set(list, forKey: storageKey)
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

// MARK: - Numeral + Noun Agreement Quiz (8 MCQs strictly from existing noun paradigm forms)

public struct NumeralNounQuizQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let paradigmID: String
    public let numeral: Int
    public let numeralLabelRu: String
    public let nounMeaningZh: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        paradigmID: String,
        numeral: Int,
        numeralLabelRu: String,
        nounMeaningZh: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.paradigmID = paradigmID
        self.numeral = numeral
        self.numeralLabelRu = numeralLabelRu
        self.nounMeaningZh = nounMeaningZh
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public enum NumeralNounQuizBuilder {
    public static func buildQuestions(from paradigms: [MorphologyParadigm], limit: Int = 8) -> [NumeralNounQuizQuestion] {
        let nouns = paradigms.filter { $0.kind == .noun }
        struct NounForms {
            let paradigm: MorphologyParadigm
            let nomSg: String
            let genSg: String
            let genPl: String
            let nomPl: String
        }
        var usable: [NounForms] = []
        for n in nouns {
            let rows = n.groups.flatMap(\.rows)
            guard let c1 = rows.first(where: { $0.caseNumber == 1 }),
                  let c2 = rows.first(where: { $0.caseNumber == 2 }),
                  let genPl = c2.secondaryForm, !genPl.isEmpty,
                  let nomPl = c1.secondaryForm, !nomPl.isEmpty else {
                continue
            }
            usable.append(NounForms(paradigm: n, nomSg: c1.primaryForm, genSg: c2.primaryForm, genPl: genPl, nomPl: nomPl))
        }
        guard !usable.isEmpty else { return [] }

        let ruleSpecs: [(num: Int, label: String, pick: (NounForms) -> String, ruleZh: String)] = [
            (1, "оди́н / одна́ / одно́ (1)", { $0.nomSg }, "数词 1 搭配第一格单数"),
            (2, "два / две (2)", { $0.genSg }, "数词 2–4 搭配第二格（属格）单数"),
            (3, "три (3)", { $0.genSg }, "数词 2–4 搭配第二格（属格）单数"),
            (4, "четы́ре (4)", { $0.genSg }, "数词 2–4 搭配第二格（属格）单数"),
            (5, "пять (5)", { $0.genPl }, "数词 5 及以上搭配第二格（属格）复数"),
            (6, "шесть (6)", { $0.genPl }, "数词 5 及以上搭配第二格（属格）复数"),
            (7, "семь (7)", { $0.genPl }, "数词 5 及以上搭配第二格（属格）复数"),
            (10, "де́сять (10)", { $0.genPl }, "数词 5 及以上搭配第二格（属格）复数")
        ]

        var result: [NumeralNounQuizQuestion] = []
        for (idx, rule) in ruleSpecs.prefix(limit).enumerated() {
            let item = usable[idx % usable.count]
            let correct = rule.pick(item)
            var distractors = Array(Set([item.nomSg, item.genSg, item.genPl, item.nomPl])).filter { $0 != correct }.sorted()
            if distractors.count < 2 {
                for other in usable where other.paradigm.id != item.paradigm.id {
                    let cand = other.genPl
                    if cand != correct && !distractors.contains(cand) {
                        distractors.append(cand)
                    }
                    if distractors.count >= 3 { break }
                }
            }
            var opts = Array(distractors.prefix(3))
            let insertAt = idx % (opts.count + 1)
            opts.insert(correct, at: insertAt)
            result.append(
                NumeralNounQuizQuestion(
                    id: "numeral-quiz-\(idx + 1)-\(item.paradigm.id)-\(rule.num)",
                    paradigmID: item.paradigm.id,
                    numeral: rule.num,
                    numeralLabelRu: rule.label,
                    nounMeaningZh: "\(item.paradigm.stressedLemma)（\(item.paradigm.meaningZh)）",
                    options: opts,
                    correctIndex: insertAt,
                    explanationZh: "\(rule.ruleZh)：\(rule.num) + \(item.paradigm.stressedLemma) 应选用 \(correct)。"
                )
            )
        }
        return result
    }
}

public enum NumeralNounWrongStore {
    public static let storageKey = "pangyi.morphology.numeralQuiz.wrongIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    @discardableResult
    public static func recordWrong(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        if !list.contains(questionID) {
            list.append(questionID)
            defaults.set(list, forKey: storageKey)
        }
        return list
    }

    @discardableResult
    public static func remove(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        list.removeAll { $0 == questionID }
        defaults.set(list, forKey: storageKey)
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
