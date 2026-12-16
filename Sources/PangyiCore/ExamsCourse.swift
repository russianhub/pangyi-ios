import Foundation

public struct ExamQuestion: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let examType: String
    public let paperLabelZh: String
    public let paperLabelRu: String
    public let year: Int
    public let topic: String
    public let topicZh: String
    public let topicRu: String
    public let promptRu: String
    public let promptZh: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String
    public let explanationRu: String
    public let keywords: [String]

    public func topicLabel(ru: Bool) -> String { ru ? topicRu : topicZh }
    public func explanation(ru: Bool) -> String { ru ? explanationRu : explanationZh }
    public func paperLabel(ru: Bool) -> String { ru ? paperLabelRu : paperLabelZh }
}

public struct ExamCourse: Codable, Equatable, Sendable {
    public let version: Int
    public let language: String
    public let noticeZh: String
    public let noticeRu: String
    public let questions: [ExamQuestion]

    public static func decode(from data: Data) throws -> ExamCourse {
        let course = try JSONDecoder().decode(ExamCourse.self, from: data)
        guard isValid(course) else { throw ServiceError.invalidResponse }
        return course
    }

    public static func isValid(_ course: ExamCourse) -> Bool {
        guard course.version == 1, course.language == "ru", course.questions.count >= 24 else {
            return false
        }
        let ids = Set(course.questions.map(\.id))
        guard ids.count == course.questions.count else { return false }
        let types = Set(course.questions.map(\.examType))
        guard types.contains("专四"), types.contains("专八"), types.contains("等级考试") else { return false }
        return course.questions.allSatisfy { q in
            q.options.count == 4 &&
            (0..<4).contains(q.correctIndex) &&
            Set(q.options).count == 4 &&
            !q.explanationZh.isEmpty && !q.explanationRu.isEmpty
        }
    }
}

public struct ExamMistakeRecord: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let questionID: String
    public var wrongCount: Int
    public var lastWrongAt: Date

    public init(questionID: String, wrongCount: Int = 1, lastWrongAt: Date = Date()) {
        self.id = questionID
        self.questionID = questionID
        self.wrongCount = wrongCount
        self.lastWrongAt = lastWrongAt
    }
}

/// 本地拍照搜题检索器：在本地题库和已有语法课里按词元与关键词匹配
public enum ExamQuestionMatcher {
    public struct MatchResult: Equatable, Sendable {
        public let matchedQuestions: [ExamQuestion]
        public let matchedGrammarLessonIDs: [String]
    }

    public static func search(
        query: String,
        questions: [ExamQuestion],
        grammarLessons: [GrammarLesson]
    ) -> MatchResult {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return MatchResult(matchedQuestions: [], matchedGrammarLessonIDs: [])
        }
        let ruTokens = Set(RussianTextProcessor.extractRussianWords(from: trimmed).map(\.foldYoKey))
        let lower = trimmed.lowercased()

        let scoredQuestions: [(ExamQuestion, Int)] = questions.compactMap { q in
            var score = 0
            let hay = (q.promptRu + " " + q.promptZh + " " + q.topicZh + " " + q.keywords.joined(separator: " ") + " " + q.options.joined(separator: " ")).lowercased()
            if hay.contains(lower) { score += 5 }
            let qTokens = Set(RussianTextProcessor.extractRussianWords(from: q.promptRu + " " + q.options.joined(separator: " ")).map(\.foldYoKey))
            score += ruTokens.intersection(qTokens).count * 2
            for kw in q.keywords where lower.contains(kw.lowercased()) || ruTokens.contains(RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(kw))) {
                score += 3
            }
            return score > 0 ? (q, score) : nil
        }
        .sorted { $0.1 > $1.1 }

        let matchedGrammar: [String] = grammarLessons.compactMap { lesson in
            let hay = (lesson.titleZh + " " + lesson.titleRu + " " + lesson.ruleZh + " " + lesson.ruleRu).lowercased()
            if hay.contains(lower) { return lesson.id }
            let lTokens = Set(RussianTextProcessor.extractRussianWords(from: lesson.titleRu + " " + lesson.examples.map(\.ru).joined(separator: " ")).map(\.foldYoKey))
            return !ruTokens.intersection(lTokens).isEmpty ? lesson.id : nil
        }

        return MatchResult(
            matchedQuestions: scoredQuestions.map(\.0),
            matchedGrammarLessonIDs: matchedGrammar
        )
    }
}


public enum PastPapersFilterStore {
    public static let yearKey = "pangyi.pastPapers.lastYear.v1"
    public static let typeKey = "pangyi.pastPapers.lastType.v1"

    public static func loadYear(defaults: UserDefaults = .standard) -> Int? {
        guard let raw = defaults.object(forKey: yearKey) else { return nil }
        if let v = raw as? Int { return v }
        if let n = raw as? NSNumber { return n.intValue }
        return nil
    }

    public static func saveYear(_ year: Int?, defaults: UserDefaults = .standard) {
        if let year {
            defaults.set(year, forKey: yearKey)
        } else {
            defaults.removeObject(forKey: yearKey)
        }
    }

    public static func loadExamType(defaults: UserDefaults = .standard) -> String? {
        guard let raw = defaults.string(forKey: typeKey), !raw.isEmpty, raw != "ALL" else { return nil }
        return raw
    }

    public static func saveExamType(_ type: String?, defaults: UserDefaults = .standard) {
        if let type, !type.isEmpty, type != "ALL" {
            defaults.set(type, forKey: typeKey)
        } else {
            defaults.removeObject(forKey: typeKey)
        }
    }
}
