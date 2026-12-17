import Foundation

public enum GrammarDecodeError: Error, LocalizedError, Equatable, Sendable {
    case invalidVersion(Int)
    case emptyLanguage
    case emptyLessons
    case emptyLessonField(lessonID: String, field: String)
    case duplicateLessonID(String)
    case emptyExamples(lessonID: String)
    case emptyExampleField(lessonID: String, index: Int, field: String)
    case emptyQuestions(lessonID: String)
    case emptyQuestionField(questionID: String, field: String)
    case duplicateQuestionID(String)
    case invalidOptionCount(questionID: String, count: Int)
    case emptyOption(questionID: String, index: Int)
    case duplicateOptions(questionID: String)
    case answerIndexOutOfBounds(questionID: String, answerIndex: Int, optionCount: Int)

    public var errorDescription: String? {
        switch self {
        case .invalidVersion(let version):
            return "Invalid grammar course version: \(version)"
        case .emptyLanguage:
            return "Grammar course language must not be empty."
        case .emptyLessons:
            return "Grammar course must contain at least one lesson."
        case .emptyLessonField(let lessonID, let field):
            return "Lesson '\(lessonID)' has empty required field '\(field)'."
        case .duplicateLessonID(let lessonID):
            return "Duplicate lesson ID: '\(lessonID)'."
        case .emptyExamples(let lessonID):
            return "Lesson '\(lessonID)' must contain at least one example."
        case .emptyExampleField(let lessonID, let index, let field):
            return "Lesson '\(lessonID)' example #\(index) has empty field '\(field)'."
        case .emptyQuestions(let lessonID):
            return "Lesson '\(lessonID)' must contain at least one question."
        case .emptyQuestionField(let questionID, let field):
            return "Question '\(questionID)' has empty required field '\(field)'."
        case .duplicateQuestionID(let questionID):
            return "Duplicate question ID: '\(questionID)'."
        case .invalidOptionCount(let questionID, let count):
            return "Question '\(questionID)' must have exactly 3 options, got \(count)."
        case .emptyOption(let questionID, let index):
            return "Question '\(questionID)' option #\(index) must not be empty."
        case .duplicateOptions(let questionID):
            return "Question '\(questionID)' has duplicate options."
        case .answerIndexOutOfBounds(let questionID, let answerIndex, let optionCount):
            return "Question '\(questionID)' answerIndex \(answerIndex) is out of bounds for \(optionCount) options."
        }
    }
}

public enum GrammarLessonGroup: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case basics
    case cases
    case verbs

    public var id: String { rawValue }

    public func title(ru: Bool) -> String {
        switch self {
        case .basics:
            return ru ? "Основы форм" : "词形基础"
        case .cases:
            return ru ? "Шесть падежей" : "俄语六格"
        case .verbs:
            return ru ? "Глаголы" : "动词核心"
        }
    }

    public func subtitle(ru: Bool) -> String {
        switch self {
        case .basics:
            return ru ? "Род, число и согласование" : "名词性数与形容词一致"
        case .cases:
            return ru ? "От 1-го до 6-го падежа" : "第一格至第六格精讲"
        case .verbs:
            return ru ? "Настоящее, прошедшее и вид" : "现在时、过去时与动词体"
        }
    }
}

public struct GrammarExample: Codable, Identifiable, Hashable, Sendable {
    public let ru: String
    public let zh: String

    public var id: String { "\(ru)|\(zh)" }

    public init(ru: String, zh: String) {
        self.ru = ru
        self.zh = zh
    }
}

public struct GrammarQuestion: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let promptZh: String
    public let promptRu: String
    public let options: [String]
    public let answerIndex: Int
    public let whyZh: String
    public let whyRu: String

    public init(
        id: String,
        promptZh: String,
        promptRu: String,
        options: [String],
        answerIndex: Int,
        whyZh: String,
        whyRu: String
    ) {
        self.id = id
        self.promptZh = promptZh
        self.promptRu = promptRu
        self.options = options
        self.answerIndex = answerIndex
        self.whyZh = whyZh
        self.whyRu = whyRu
    }

    public var correctOption: String? {
        guard options.indices.contains(answerIndex) else { return nil }
        return options[answerIndex]
    }

    public func localizedPrompt(ru: Bool) -> String {
        ru ? promptRu : promptZh
    }

    public func localizedWhy(ru: Bool) -> String {
        ru ? whyRu : whyZh
    }
}

public struct GrammarLesson: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let ruleZh: String
    public let ruleRu: String
    public let examples: [GrammarExample]
    public let questions: [GrammarQuestion]

    public init(
        id: String,
        titleZh: String,
        titleRu: String,
        ruleZh: String,
        ruleRu: String,
        examples: [GrammarExample],
        questions: [GrammarQuestion]
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.ruleZh = ruleZh
        self.ruleRu = ruleRu
        self.examples = examples
        self.questions = questions
    }

    public var group: GrammarLessonGroup {
        if id.hasPrefix("case-") {
            return .cases
        }
        if id.hasPrefix("verb-") {
            return .verbs
        }
        return .basics
    }

    public func localizedTitle(ru: Bool) -> String {
        ru ? titleRu : titleZh
    }

    public func localizedRule(ru: Bool) -> String {
        ru ? ruleRu : ruleZh
    }
}

public struct GrammarGroupedSection: Identifiable, Hashable, Sendable {
    public let group: GrammarLessonGroup
    public let lessons: [GrammarLesson]

    public var id: String { group.rawValue }

    public init(group: GrammarLessonGroup, lessons: [GrammarLesson]) {
        self.group = group
        self.lessons = lessons
    }
}

public struct GrammarCourse: Codable, Hashable, Sendable {
    public let version: Int
    public let language: String
    public let lessons: [GrammarLesson]

    public init(version: Int = 1, language: String = "ru", lessons: [GrammarLesson]) {
        self.version = version
        self.language = language
        self.lessons = lessons
    }

    public static func decode(from data: Data) throws -> GrammarCourse {
        let decoder = JSONDecoder()
        let course = try decoder.decode(GrammarCourse.self, from: data)
        try validate(course)
        return course
    }

    public static func normalizeSearchText(_ text: String) -> String {
        let withoutStress = RussianTextProcessor.stripAcuteAccents(from: text)
        return withoutStress
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    public func searchLessons(query: String) -> [GrammarLesson] {
        let normalizedQuery = Self.normalizeSearchText(query)
        guard !normalizedQuery.isEmpty else { return lessons }

        return lessons.filter { lesson in
            if Self.normalizeSearchText(lesson.id).contains(normalizedQuery)
                || Self.normalizeSearchText(lesson.titleZh).contains(normalizedQuery)
                || Self.normalizeSearchText(lesson.titleRu).contains(normalizedQuery)
                || Self.normalizeSearchText(lesson.ruleZh).contains(normalizedQuery)
                || Self.normalizeSearchText(lesson.ruleRu).contains(normalizedQuery) {
                return true
            }
            return lesson.examples.contains { example in
                Self.normalizeSearchText(example.ru).contains(normalizedQuery)
                    || Self.normalizeSearchText(example.zh).contains(normalizedQuery)
            }
        }
    }

    public func groupedLessons(matching query: String = "") -> [GrammarGroupedSection] {
        let matched = searchLessons(query: query)
        return GrammarLessonGroup.allCases.compactMap { group in
            let items = matched.filter { $0.group == group }
            guard !items.isEmpty else { return nil }
            return GrammarGroupedSection(group: group, lessons: items)
        }
    }

    public func nextLesson(after lessonID: String) -> GrammarLesson? {
        guard let index = lessons.firstIndex(where: { $0.id == lessonID }) else {
            return nil
        }
        let nextIndex = lessons.index(after: index)
        guard nextIndex < lessons.endIndex else { return nil }
        return lessons[nextIndex]
    }

    private static func validate(_ course: GrammarCourse) throws {
        guard course.version > 0 else {
            throw GrammarDecodeError.invalidVersion(course.version)
        }
        guard !course.language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GrammarDecodeError.emptyLanguage
        }
        guard !course.lessons.isEmpty else {
            throw GrammarDecodeError.emptyLessons
        }

        var seenLessonIDs = Set<String>()
        var seenQuestionIDs = Set<String>()

        for lesson in course.lessons {
            let trimmedLessonID = lesson.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedLessonID.isEmpty else {
                throw GrammarDecodeError.emptyLessonField(lessonID: lesson.id, field: "id")
            }
            guard seenLessonIDs.insert(trimmedLessonID).inserted else {
                throw GrammarDecodeError.duplicateLessonID(trimmedLessonID)
            }

            let lessonFields: [(String, String)] = [
                ("titleZh", lesson.titleZh),
                ("titleRu", lesson.titleRu),
                ("ruleZh", lesson.ruleZh),
                ("ruleRu", lesson.ruleRu)
            ]
            for (field, value) in lessonFields {
                guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw GrammarDecodeError.emptyLessonField(lessonID: trimmedLessonID, field: field)
                }
            }

            guard !lesson.examples.isEmpty else {
                throw GrammarDecodeError.emptyExamples(lessonID: trimmedLessonID)
            }
            for (exIndex, example) in lesson.examples.enumerated() {
                if example.ru.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    throw GrammarDecodeError.emptyExampleField(lessonID: trimmedLessonID, index: exIndex, field: "ru")
                }
                if example.zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    throw GrammarDecodeError.emptyExampleField(lessonID: trimmedLessonID, index: exIndex, field: "zh")
                }
            }

            guard !lesson.questions.isEmpty else {
                throw GrammarDecodeError.emptyQuestions(lessonID: trimmedLessonID)
            }
            for question in lesson.questions {
                let trimmedQID = question.id.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedQID.isEmpty else {
                    throw GrammarDecodeError.emptyQuestionField(questionID: question.id, field: "id")
                }
                guard seenQuestionIDs.insert(trimmedQID).inserted else {
                    throw GrammarDecodeError.duplicateQuestionID(trimmedQID)
                }

                let qFields: [(String, String)] = [
                    ("promptZh", question.promptZh),
                    ("promptRu", question.promptRu),
                    ("whyZh", question.whyZh),
                    ("whyRu", question.whyRu)
                ]
                for (field, value) in qFields {
                    guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw GrammarDecodeError.emptyQuestionField(questionID: trimmedQID, field: field)
                    }
                }

                guard question.options.count == 3 else {
                    throw GrammarDecodeError.invalidOptionCount(questionID: trimmedQID, count: question.options.count)
                }

                var trimmedOptions = Set<String>()
                for (optIdx, opt) in question.options.enumerated() {
                    let trimmedOpt = opt.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedOpt.isEmpty else {
                        throw GrammarDecodeError.emptyOption(questionID: trimmedQID, index: optIdx)
                    }
                    guard trimmedOptions.insert(trimmedOpt).inserted else {
                        throw GrammarDecodeError.duplicateOptions(questionID: trimmedQID)
                    }
                }

                guard question.options.indices.contains(question.answerIndex) else {
                    throw GrammarDecodeError.answerIndexOutOfBounds(
                        questionID: trimmedQID,
                        answerIndex: question.answerIndex,
                        optionCount: question.options.count
                    )
                }
            }
        }
    }
}

public struct GrammarAnswerOutcome: Hashable, Sendable {
    public let questionID: String
    public let selectedIndex: Int
    public let isCorrect: Bool

    public init(questionID: String, selectedIndex: Int, isCorrect: Bool) {
        self.questionID = questionID
        self.selectedIndex = selectedIndex
        self.isCorrect = isCorrect
    }
}

public struct GrammarLessonAttempt: Hashable, Sendable {
    public let lessonID: String
    public let questions: [GrammarQuestion]
    public let isRetryWrongOnly: Bool
    public private(set) var currentIndex: Int = 0
    public private(set) var outcomesByQuestionID: [String: GrammarAnswerOutcome] = [:]

    public init(
        lessonID: String,
        questions: [GrammarQuestion],
        isRetryWrongOnly: Bool = false
    ) {
        self.lessonID = lessonID
        self.questions = questions
        self.isRetryWrongOnly = isRetryWrongOnly
    }

    public var currentQuestion: GrammarQuestion? {
        guard questions.indices.contains(currentIndex) else { return nil }
        return questions[currentIndex]
    }

    public var currentOutcome: GrammarAnswerOutcome? {
        guard let question = currentQuestion else { return nil }
        return outcomesByQuestionID[question.id]
    }

    public var isCurrentQuestionAnswered: Bool {
        currentOutcome != nil
    }

    public var isFinished: Bool {
        questions.isEmpty || (outcomesByQuestionID.count >= questions.count && currentIndex >= questions.count)
    }

    public var answeredCount: Int {
        outcomesByQuestionID.count
    }

    public var correctCount: Int {
        outcomesByQuestionID.values.filter(\.isCorrect).count
    }

    public var wrongQuestions: [GrammarQuestion] {
        questions.filter { question in
            guard let outcome = outcomesByQuestionID[question.id] else { return false }
            return !outcome.isCorrect
        }
    }

    public var accuracy: Double {
        guard !questions.isEmpty else { return 0 }
        return Double(correctCount) / Double(questions.count)
    }

    public var accuracyPercentage: Int {
        Int((accuracy * 100).rounded())
    }

    public var progressFraction: Double {
        guard !questions.isEmpty else { return 0 }
        return min(max(Double(answeredCount) / Double(questions.count), 0), 1)
    }

    @discardableResult
    public mutating func submit(optionIndex: Int) -> GrammarAnswerOutcome? {
        guard let question = currentQuestion else { return nil }
        if let existing = outcomesByQuestionID[question.id] {
            return existing
        }
        guard question.options.indices.contains(optionIndex) else {
            return nil
        }
        let outcome = GrammarAnswerOutcome(
            questionID: question.id,
            selectedIndex: optionIndex,
            isCorrect: optionIndex == question.answerIndex
        )
        outcomesByQuestionID[question.id] = outcome
        return outcome
    }

    public mutating func advance() {
        guard currentOutcome != nil, currentIndex < questions.count else { return }
        currentIndex += 1
    }
}

public struct GrammarLessonProgress: Codable, Hashable, Sendable {
    public let lessonID: String
    public private(set) var latestCorrectnessByQuestionID: [String: Bool]
    public private(set) var selectedIndexByQuestionID: [String: Int]

    public init(
        lessonID: String,
        latestCorrectnessByQuestionID: [String: Bool] = [:],
        selectedIndexByQuestionID: [String: Int] = [:]
    ) {
        self.lessonID = lessonID
        self.latestCorrectnessByQuestionID = latestCorrectnessByQuestionID
        self.selectedIndexByQuestionID = selectedIndexByQuestionID
    }

    enum CodingKeys: String, CodingKey {
        case lessonID, latestCorrectnessByQuestionID, selectedIndexByQuestionID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lessonID = try c.decode(String.self, forKey: .lessonID)
        self.latestCorrectnessByQuestionID = try c.decodeIfPresent([String: Bool].self, forKey: .latestCorrectnessByQuestionID) ?? [:]
        self.selectedIndexByQuestionID = try c.decodeIfPresent([String: Int].self, forKey: .selectedIndexByQuestionID) ?? [:]
    }

    public func answeredCount(in lesson: GrammarLesson) -> Int {
        let validIDs = Set(lesson.questions.map(\.id))
        return Set(latestCorrectnessByQuestionID.keys).intersection(validIDs).count
    }

    public func correctCount(in lesson: GrammarLesson) -> Int {
        lesson.questions.filter { latestCorrectnessByQuestionID[$0.id] == true }.count
    }

    public func isCompleted(in lesson: GrammarLesson) -> Bool {
        !lesson.questions.isEmpty && answeredCount(in: lesson) >= lesson.questions.count
    }

    public func wrongQuestions(in lesson: GrammarLesson) -> [GrammarQuestion] {
        lesson.questions.filter { latestCorrectnessByQuestionID[$0.id] == false }
    }

    public func accuracyPercentage(in lesson: GrammarLesson) -> Int {
        let answered = answeredCount(in: lesson)
        guard answered > 0 else { return 0 }
        return Int(((Double(correctCount(in: lesson)) / Double(answered)) * 100).rounded())
    }

    public mutating func record(questionID: String, isCorrect: Bool) {
        latestCorrectnessByQuestionID[questionID] = isCorrect
    }

    public mutating func record(questionID: String, selectedIndex: Int, isCorrect: Bool) {
        latestCorrectnessByQuestionID[questionID] = isCorrect
        selectedIndexByQuestionID[questionID] = selectedIndex
    }
}

public struct GrammarCourseProgressState: Hashable, Sendable {
    public private(set) var progressByLessonID: [String: GrammarLessonProgress] = [:]
    public private(set) var attemptsByLessonID: [String: GrammarLessonAttempt] = [:]
    public var lastVisitedLessonID: String?

    public init() {}

    public func progress(for lessonID: String) -> GrammarLessonProgress {
        progressByLessonID[lessonID] ?? GrammarLessonProgress(lessonID: lessonID)
    }

    public func attempt(for lesson: GrammarLesson) -> GrammarLessonAttempt {
        if let existing = attemptsByLessonID[lesson.id] {
            return existing
        }
        return GrammarLessonAttempt(lessonID: lesson.id, questions: lesson.questions, isRetryWrongOnly: false)
    }

    public mutating func ensureAttempt(for lesson: GrammarLesson) -> GrammarLessonAttempt {
        lastVisitedLessonID = lesson.id
        if let existing = attemptsByLessonID[lesson.id] {
            return existing
        }
        let fresh = GrammarLessonAttempt(lessonID: lesson.id, questions: lesson.questions, isRetryWrongOnly: false)
        attemptsByLessonID[lesson.id] = fresh
        return fresh
    }

    @discardableResult
    public mutating func submitAnswer(
        for lesson: GrammarLesson,
        optionIndex: Int
    ) -> GrammarAnswerOutcome? {
        var current = ensureAttempt(for: lesson)
        guard let outcome = current.submit(optionIndex: optionIndex) else {
            return nil
        }
        attemptsByLessonID[lesson.id] = current
        var lessonProgress = progress(for: lesson.id)
        lessonProgress.record(questionID: outcome.questionID, selectedIndex: outcome.selectedIndex, isCorrect: outcome.isCorrect)
        progressByLessonID[lesson.id] = lessonProgress
        return outcome
    }

    public mutating func advance(for lesson: GrammarLesson) {
        var current = ensureAttempt(for: lesson)
        current.advance()
        attemptsByLessonID[lesson.id] = current
    }

    @discardableResult
    public mutating func startRetryWrong(for lesson: GrammarLesson) -> GrammarLessonAttempt {
        let wrongFromAttempt = attemptsByLessonID[lesson.id]?.wrongQuestions ?? []
        let wrongFromProgress = progress(for: lesson.id).wrongQuestions(in: lesson)
        let targets = !wrongFromAttempt.isEmpty ? wrongFromAttempt : wrongFromProgress
        let retryQuestions = targets.isEmpty ? lesson.questions : targets
        let retryAttempt = GrammarLessonAttempt(
            lessonID: lesson.id,
            questions: retryQuestions,
            isRetryWrongOnly: !targets.isEmpty
        )
        attemptsByLessonID[lesson.id] = retryAttempt
        lastVisitedLessonID = lesson.id
        return retryAttempt
    }

    @discardableResult
    public mutating func startFreshAttempt(for lesson: GrammarLesson) -> GrammarLessonAttempt {
        let fresh = GrammarLessonAttempt(
            lessonID: lesson.id,
            questions: lesson.questions,
            isRetryWrongOnly: false
        )
        attemptsByLessonID[lesson.id] = fresh
        lastVisitedLessonID = lesson.id
        return fresh
    }

    public func completedLessonCount(in course: GrammarCourse) -> Int {
        course.lessons.filter { progress(for: $0.id).isCompleted(in: $0) }.count
    }

    public func completionFraction(in course: GrammarCourse) -> Double {
        guard !course.lessons.isEmpty else { return 0 }
        return min(max(Double(completedLessonCount(in: course)) / Double(course.lessons.count), 0), 1)
    }

    public func groupCompletedCount(for group: GrammarLessonGroup, in course: GrammarCourse) -> (completed: Int, total: Int) {
        let groupLessons = course.lessons.filter { $0.group == group }
        let completed = groupLessons.filter { progress(for: $0.id).isCompleted(in: $0) }.count
        return (completed, groupLessons.count)
    }

    public func continueLearningLesson(in course: GrammarCourse) -> GrammarLesson? {
        guard !course.lessons.isEmpty else { return nil }
        if let lastID = lastVisitedLessonID,
           let lastLesson = course.lessons.first(where: { $0.id == lastID }),
           !progress(for: lastLesson.id).isCompleted(in: lastLesson) {
            return lastLesson
        }
        if let firstIncomplete = course.lessons.first(where: { !progress(for: $0.id).isCompleted(in: $0) }) {
            return firstIncomplete
        }
        return course.lessons.first
    }

    public func lastVisitedLesson(in course: GrammarCourse) -> GrammarLesson? {
        guard let lastID = lastVisitedLessonID else { return nil }
        return course.lessons.first(where: { $0.id == lastID })
    }

    public static let storageKey = "pangyi.grammar.progress.v1"

    public func save(to defaults: UserDefaults = .standard) {
        let snapshot = GrammarProgressSnapshot(
            progressByLessonID: progressByLessonID,
            lastVisitedLessonID: lastVisitedLessonID
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    public static func load(from defaults: UserDefaults = .standard) -> GrammarCourseProgressState {
        var state = GrammarCourseProgressState()
        guard let data = defaults.data(forKey: Self.storageKey),
              let snapshot = try? JSONDecoder().decode(GrammarProgressSnapshot.self, from: data) else {
            return state
        }
        state.progressByLessonID = snapshot.progressByLessonID
        state.lastVisitedLessonID = snapshot.lastVisitedLessonID
        return state
    }
}

public struct GrammarProgressSnapshot: Codable, Equatable, Sendable {
    public let progressByLessonID: [String: GrammarLessonProgress]
    public let lastVisitedLessonID: String?

    public init(progressByLessonID: [String: GrammarLessonProgress], lastVisitedLessonID: String?) {
        self.progressByLessonID = progressByLessonID
        self.lastVisitedLessonID = lastVisitedLessonID
    }
}


public struct KnowledgeSearchHit: Identifiable, Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case grammar
        case morphology
        case exam
    }

    public let id: String
    public let kind: Kind
    public let title: String
    public let subtitle: String
    public let targetID: String

    public init(id: String, kind: Kind, title: String, subtitle: String, targetID: String) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.targetID = targetID
    }
}

/// 本地知识点跨库索引器（语法课 + 变格变位表 + 考试解析，不新开网络搜索）
public enum LocalKnowledgeIndexer {
    public static func search(
        query: String,
        grammar: [GrammarLesson],
        paradigms: [MorphologyParadigm],
        exams: [ExamQuestion],
        ru: Bool = false
    ) -> [KnowledgeSearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        var hits: [KnowledgeSearchHit] = []

        for lesson in grammar {
            let hay = (lesson.titleZh + " " + lesson.titleRu + " " + lesson.ruleZh + " " + lesson.ruleRu).lowercased()
            if hay.contains(q) {
                hits.append(KnowledgeSearchHit(
                    id: "gram:\(lesson.id)",
                    kind: .grammar,
                    title: ru ? lesson.titleRu : lesson.titleZh,
                    subtitle: ru ? "Урок грамматики" : "语法课 · 点击打开本课",
                    targetID: lesson.id
                ))
            }
        }

        for p in paradigms {
            let hay = (p.lemma + " " + p.meaningZh + " " + p.meaningRu + " " + p.stressPatternZh + " " + p.usageNoteZh).lowercased()
            if hay.contains(q) {
                hits.append(KnowledgeSearchHit(
                    id: "morph:\(p.id)",
                    kind: .morphology,
                    title: "\(p.stressedLemma) · \(ru ? p.meaningRu : p.meaningZh)",
                    subtitle: ru ? "Таблица склонения/спряжения" : "变格变位表 · 点击打开词形课",
                    targetID: p.id
                ))
            }
        }

        for ex in exams {
            let hay = (ex.topicZh + " " + ex.topicRu + " " + ex.promptRu + " " + ex.explanationZh + " " + ex.keywords.joined(separator: " ")).lowercased()
            if hay.contains(q) {
                hits.append(KnowledgeSearchHit(
                    id: "exam:\(ex.id)",
                    kind: .exam,
                    title: "\(ex.examType) · \(ru ? ex.topicRu : ex.topicZh)",
                    subtitle: ru ? ex.explanationRu : ex.explanationZh,
                    targetID: ex.id
                ))
            }
        }
        return hits
    }
}

// MARK: - Preposition + Case Quiz (8 MCQs derived from existing GrammarCourse lessons)

public struct PrepositionCaseQuizQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let lessonID: String
    public let preposition: String
    public let contextExampleRu: String
    public let contextExampleZh: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        lessonID: String,
        preposition: String,
        contextExampleRu: String,
        contextExampleZh: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.lessonID = lessonID
        self.preposition = preposition
        self.contextExampleRu = contextExampleRu
        self.contextExampleZh = contextExampleZh
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public enum PrepositionCaseQuizBuilder {
    public static func buildQuestions(from lessons: [GrammarLesson], limit: Int = 8) -> [PrepositionCaseQuizQuestion] {
        let byID = Dictionary(lessons.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let allCases = ["第二格（属格）", "第三格（与格）", "第四格（宾格）", "第五格（工具格）", "第六格（前置格）"]
        let specs: [(id: String, lessonID: String, prep: String, correctCase: String, fallbackRu: String, fallbackZh: String, note: String)] = [
            ("prep-1-bez", "case-2-genitive", "без（没有）", "第二格（属格）", "Я пью чай без са́хара.", "我喝不加糖的茶。", "前置词 без 固定要求第二格（属格）。"),
            ("prep-2-iz", "case-prepositions", "из（从……内部出来）", "第二格（属格）", "Студе́нт вы́шел из кла́сса.", "学生走出教室。", "表示从内部离开的前置词 из 要求第二格（属格）。"),
            ("prep-3-k", "case-3-dative", "к（朝向某人/靠近）", "第三格（与格）", "Мы идём к дру́гу.", "我们去朋友那里。", "前置词 к 固定要求第三格（与格）。"),
            ("prep-4-po", "case-3-dative", "по（沿着/按学科）", "第三格（与格）", "Мы гуля́ем по па́рку.", "我们在公园里散步。", "表示沿着某处或按科目时，前置词 по 要求第三格（与格）。"),
            ("prep-5-cherez", "case-4-accusative", "че́рез（穿过/过多久）", "第四格（宾格）", "Мы встре́тимся че́рез час.", "我们一小时后见面。", "前置词 че́рез 固定要求第四格（宾格）。"),
            ("prep-6-s", "case-5-instrumental", "с（和……一起）", "第五格（工具格）", "Я пью ко́фе с молоко́м.", "我喝加奶咖啡。", "表示伴随关系的 с 要求第五格（工具格）。"),
            ("prep-7-pered", "case-5-instrumental", "пе́ред（在……之前）", "第五格（工具格）", "Пе́ред уро́ком мы повторя́ем слова́.", "上课前我们复习单词。", "前置词 пе́ред 固定要求第五格（工具格）。"),
            ("prep-8-o", "case-6-prepositional", "о / об（关于）", "第六格（前置格）", "Мы говори́м о но́вом фи́льме.", "我们在谈论新电影。", "表示「关于」的前置词 о / об 固定要求第六格（前置格）。")
        ]

        return specs.prefix(limit).enumerated().map { idx, spec in
            let lesson = byID[spec.lessonID]
            let matchedExample = lesson?.examples.first
            let exRu = matchedExample?.ru ?? spec.fallbackRu
            let exZh = matchedExample?.zh ?? spec.fallbackZh
            var distractors = allCases.filter { $0 != spec.correctCase }
            distractors = Array(distractors.prefix(3))
            let insertAt = idx % (distractors.count + 1)
            distractors.insert(spec.correctCase, at: insertAt)
            return PrepositionCaseQuizQuestion(
                id: spec.id,
                lessonID: lesson?.id ?? spec.lessonID,
                preposition: spec.prep,
                contextExampleRu: exRu,
                contextExampleZh: exZh,
                options: distractors,
                correctIndex: insertAt,
                explanationZh: spec.note
            )
        }
    }
}

public enum PrepositionCaseWrongStore {
    public static let storageKey = "pangyi.grammar.prepQuiz.wrongIDs.v1"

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

// MARK: - Adjective Gender Quiz (8 MCQs grounded in existing GrammarCourse lessons)

public struct AdjectiveGenderQuizQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let lessonID: String
    public let masculineForm: String
    public let meaningZh: String
    public let targetGenderZh: String
    public let targetGenderRu: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        lessonID: String,
        masculineForm: String,
        meaningZh: String,
        targetGenderZh: String,
        targetGenderRu: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.lessonID = lessonID
        self.masculineForm = masculineForm
        self.meaningZh = meaningZh
        self.targetGenderZh = targetGenderZh
        self.targetGenderRu = targetGenderRu
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public enum AdjectiveGenderQuizBuilder {
    public static func buildQuestions(from lessons: [GrammarLesson], limit: Int = 8) -> [AdjectiveGenderQuizQuestion] {
        let agreementLessonID = lessons.first(where: { $0.id == "adjective-agreement" })?.id ?? lessons.first?.id ?? "adjective-agreement"
        let specs: [(id: String, masc: String, meaningZh: String, genderZh: String, genderRu: String, correct: String, distractors: [String], note: String)] = [
            ("adj-1-novyy-f", "но́вый", "新的", "阴性单数", "женский род", "но́вая", ["но́вое", "но́вые", "но́вого"], "硬变化阳性形容词 -ый 的阴性形式把词尾变为 -ая：но́вая。"),
            ("adj-2-novyy-n", "но́вый", "新的", "中性单数", "средний род", "но́вое", ["но́вая", "но́вые", "но́вым"], "硬变化阳性形容词 -ый 的中性形式把词尾变为 -ое：но́вое。"),
            ("adj-3-bolshoy-f", "большо́й", "大的", "阴性单数", "женский род", "больша́я", ["большо́е", "больши́е", "большо́го"], "重音在词尾的 -ой 形容词阴性作 -а́я：больша́я。"),
            ("adj-4-bolshoy-n", "большо́й", "大的", "中性单数", "средний род", "большо́е", ["больша́я", "больши́е", "большо́м"], "重音在词尾的 -ой 形容词中性作 -о́е：большо́е。"),
            ("adj-5-russkiy-f", "ру́сский", "俄语的/俄罗斯的", "阴性单数", "женский род", "ру́сская", ["ру́сское", "ру́сские", "ру́сским"], "词干以 к 结尾的形容词阴性单数为 -ая：ру́сская。"),
            ("adj-6-horoshiy-n", "хоро́ший", "好的", "中性单数", "средний род", "хоро́шее", ["хоро́шая", "хоро́шие", "хоро́шое"], "词干以嘘音 ш 结尾且词尾非重读时，中性写 -ее：хоро́шее。"),
            ("adj-7-siniy-f", "си́ний", "深蓝色的", "阴性单数", "женский род", "си́няя", ["си́нее", "си́ние", "си́ная"], "软变化形容词 -ний 的阴性单数词尾为 -яя：си́няя。"),
            ("adj-8-siniy-n", "си́ний", "深蓝色的", "中性单数", "средний род", "си́нее", ["си́няя", "си́ние", "си́ное"], "软变化形容词 -ний 的中性单数词尾为 -ее：си́нее。")
        ]
        return specs.prefix(limit).enumerated().map { idx, s in
            var opts = s.distractors
            let insertAt = idx % (opts.count + 1)
            opts.insert(s.correct, at: insertAt)
            return AdjectiveGenderQuizQuestion(
                id: s.id,
                lessonID: agreementLessonID,
                masculineForm: s.masc,
                meaningZh: s.meaningZh,
                targetGenderZh: s.genderZh,
                targetGenderRu: s.genderRu,
                options: opts,
                correctIndex: insertAt,
                explanationZh: s.note
            )
        }
    }
}

public enum AdjectiveGenderWrongStore {
    public static let storageKey = "pangyi.grammar.adjGenderQuiz.wrongIDs.v1"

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


// MARK: - X10 Grammar Mastery Map

public struct GrammarGroupMastery: Identifiable, Equatable, Sendable {
    public let group: GrammarLessonGroup
    public let totalLessons: Int
    public let completedLessons: Int
    public let correctQuestions: Int
    public let totalQuestions: Int
    public let nextRecommendedLessonID: String?

    public var id: String { group.rawValue }

    public var accuracy: Double {
        guard totalQuestions > 0 else { return 0 }
        return Double(correctQuestions) / Double(totalQuestions)
    }
}

public extension GrammarCourseProgressState {
    func masteryByGroup(for course: GrammarCourse) -> [GrammarGroupMastery] {
        GrammarLessonGroup.allCases.map { group in
            let lessons = course.lessons.filter { $0.group == group }
            var completed = 0
            var correctSum = 0
            var totalQ = 0
            var nextLesson: String?
            for lesson in lessons {
                let p = progress(for: lesson.id)
                let qCount = lesson.questions.count
                let cCount = p.correctCount(in: lesson)
                totalQ += qCount
                correctSum += cCount
                if qCount > 0 && cCount == qCount {
                    completed += 1
                } else if nextLesson == nil {
                    nextLesson = lesson.id
                }
            }
            return GrammarGroupMastery(
                group: group,
                totalLessons: lessons.count,
                completedLessons: completed,
                correctQuestions: correctSum,
                totalQuestions: totalQ,
                nextRecommendedLessonID: nextLesson
            )
        }
    }
}
