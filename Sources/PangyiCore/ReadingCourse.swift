import Foundation

public enum ReadingLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case a1 = "A1"
    case a2 = "A2"
    case b1 = "B1"

    public var id: String { rawValue }

    public func title(ru: Bool) -> String {
        switch self {
        case .a1: return ru ? "A1 · Начальный" : "A1 · 入门级"
        case .a2: return ru ? "A2 · Базовый" : "A2 · 基础级"
        case .b1: return ru ? "B1 · Средний" : "B1 · 进阶级"
        }
    }
}

public struct ReadingSentence: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let ruText: String
    public let stressedRu: String
    public let zhText: String

    public init(id: String, ruText: String, stressedRu: String, zhText: String) {
        self.id = id
        self.ruText = ruText
        self.stressedRu = stressedRu
        self.zhText = zhText
    }
}

public struct ReadingParagraph: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let index: Int
    public let sentences: [ReadingSentence]

    public var id: Int { index }

    public init(index: Int, sentences: [ReadingSentence]) {
        self.index = index
        self.sentences = sentences
    }
}

public struct ReadingKeyword: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let word: String
    public let stressed: String
    public let pos: String
    public let zh: String

    public var id: String { word + "::" + zh }

    public init(word: String, stressed: String, pos: String, zh: String) {
        self.word = word
        self.stressed = stressed
        self.pos = pos
        self.zh = zh
    }
}

public struct ReadingQuestion: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let promptZh: String
    public let promptRu: String
    public let optionsZh: [String]
    public let optionsRu: [String]
    public let correctIndex: Int
    public let explanationZh: String
    public let explanationRu: String

    public init(
        id: String,
        promptZh: String,
        promptRu: String,
        optionsZh: [String],
        optionsRu: [String],
        correctIndex: Int,
        explanationZh: String,
        explanationRu: String
    ) {
        self.id = id
        self.promptZh = promptZh
        self.promptRu = promptRu
        self.optionsZh = optionsZh
        self.optionsRu = optionsRu
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
        self.explanationRu = explanationRu
    }

    public func prompt(ru: Bool) -> String { ru ? promptRu : promptZh }
    public func options(ru: Bool) -> [String] { ru ? optionsRu : optionsZh }
    public func explanation(ru: Bool) -> String { ru ? explanationRu : explanationZh }
}

/// 轻量级文章列表摘要（与正文分开加载，减少首屏流量）
public struct ReadingArticleSummary: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let version: Int
    public let level: ReadingLevel
    public let topicRu: String
    public let topicZh: String
    public let titleRu: String
    public let titleZh: String
    public let summaryRu: String
    public let summaryZh: String
    public let estimatedMinutes: Int
    public let paragraphCount: Int
    public let sentenceCount: Int
    public let questionCount: Int

    public init(
        id: String,
        version: Int,
        level: ReadingLevel,
        topicRu: String,
        topicZh: String,
        titleRu: String,
        titleZh: String,
        summaryRu: String,
        summaryZh: String,
        estimatedMinutes: Int,
        paragraphCount: Int,
        sentenceCount: Int,
        questionCount: Int
    ) {
        self.id = id
        self.version = version
        self.level = level
        self.topicRu = topicRu
        self.topicZh = topicZh
        self.titleRu = titleRu
        self.titleZh = titleZh
        self.summaryRu = summaryRu
        self.summaryZh = summaryZh
        self.estimatedMinutes = estimatedMinutes
        self.paragraphCount = paragraphCount
        self.sentenceCount = sentenceCount
        self.questionCount = questionCount
    }

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
    public func summary(ru: Bool) -> String { ru ? summaryRu : summaryZh }
    public func topic(ru: Bool) -> String { ru ? topicRu : topicZh }
}

/// 完整分级阅读文章正文（按需单独加载）
public struct ReadingArticle: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let version: Int
    public let level: ReadingLevel
    public let topicRu: String
    public let topicZh: String
    public let titleRu: String
    public let titleZh: String
    public let summaryRu: String
    public let summaryZh: String
    public let estimatedMinutes: Int
    public let paragraphs: [ReadingParagraph]
    public let keywords: [ReadingKeyword]
    public let questions: [ReadingQuestion]

    public init(
        id: String,
        version: Int,
        level: ReadingLevel,
        topicRu: String,
        topicZh: String,
        titleRu: String,
        titleZh: String,
        summaryRu: String,
        summaryZh: String,
        estimatedMinutes: Int,
        paragraphs: [ReadingParagraph],
        keywords: [ReadingKeyword],
        questions: [ReadingQuestion]
    ) {
        self.id = id
        self.version = version
        self.level = level
        self.topicRu = topicRu
        self.topicZh = topicZh
        self.titleRu = titleRu
        self.titleZh = titleZh
        self.summaryRu = summaryRu
        self.summaryZh = summaryZh
        self.estimatedMinutes = estimatedMinutes
        self.paragraphs = paragraphs
        self.keywords = keywords
        self.questions = questions
    }

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
    public func summary(ru: Bool) -> String { ru ? summaryRu : summaryZh }
    public func topic(ru: Bool) -> String { ru ? topicRu : topicZh }

    public var allSentences: [ReadingSentence] {
        paragraphs.flatMap(\.sentences)
    }

    public func makeSummary() -> ReadingArticleSummary {
        ReadingArticleSummary(
            id: id,
            version: version,
            level: level,
            topicRu: topicRu,
            topicZh: topicZh,
            titleRu: titleRu,
            titleZh: titleZh,
            summaryRu: summaryRu,
            summaryZh: summaryZh,
            estimatedMinutes: estimatedMinutes,
            paragraphCount: paragraphs.count,
            sentenceCount: allSentences.count,
            questionCount: questions.count
        )
    }
}

public struct ReadingListPayload: Codable, Equatable, Sendable {
    public let version: Int
    public let language: String
    public let sampleSummary: ReadingArticleSummary
    public let articles: [ReadingArticleSummary]

    public static func decode(from data: Data) throws -> ReadingListPayload {
        let payload = try JSONDecoder().decode(ReadingListPayload.self, from: data)
        guard ReadingValidator.isValid(list: payload) else {
            throw ServiceError.invalidResponse
        }
        return payload
    }
}

public struct ReadingArticlePayload: Codable, Equatable, Sendable {
    public let version: Int
    public let language: String
    public let article: ReadingArticle

    public static func decode(from data: Data) throws -> ReadingArticlePayload {
        let payload = try JSONDecoder().decode(ReadingArticlePayload.self, from: data)
        guard ReadingValidator.isValid(article: payload.article) else {
            throw ServiceError.invalidResponse
        }
        return payload
    }
}

public struct ReadingNewsItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let publishedDate: String
    public let topic: String
    public let topicZh: String
    public let topicRu: String
    public let titleRu: String
    public let titleZh: String
    public let summaryRu: String
    public let summaryZh: String
    public let isSampleExercise: Bool
    public let sourceNameZh: String
    public let sourceNameRu: String
    public let sourceURL: String?
    public let sentences: [ReadingSentence]
    public let keywords: [ReadingKeyword]

    public init(
        id: String,
        publishedDate: String,
        topic: String,
        topicZh: String,
        topicRu: String,
        titleRu: String,
        titleZh: String,
        summaryRu: String,
        summaryZh: String,
        isSampleExercise: Bool,
        sourceNameZh: String,
        sourceNameRu: String,
        sourceURL: String?,
        sentences: [ReadingSentence],
        keywords: [ReadingKeyword]
    ) {
        self.id = id
        self.publishedDate = publishedDate
        self.topic = topic
        self.topicZh = topicZh
        self.topicRu = topicRu
        self.titleRu = titleRu
        self.titleZh = titleZh
        self.summaryRu = summaryRu
        self.summaryZh = summaryZh
        self.isSampleExercise = isSampleExercise
        self.sourceNameZh = sourceNameZh
        self.sourceNameRu = sourceNameRu
        self.sourceURL = sourceURL
        self.sentences = sentences
        self.keywords = keywords
    }

    public func title(ru: Bool) -> String { ru ? titleRu : titleZh }
    public func summary(ru: Bool) -> String { ru ? summaryRu : summaryZh }
    public func topicLabel(ru: Bool) -> String { ru ? topicRu : topicZh }
    public func sourceLabel(ru: Bool) -> String { ru ? sourceNameRu : sourceNameZh }

    public var verifiedSourceURL: URL? {
        guard let raw = sourceURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw),
              url.scheme == "https",
              url.host != nil else {
            return nil
        }
        return url
    }
}

public struct ReadingNewsPayload: Codable, Equatable, Sendable {
    public let version: Int
    public let language: String
    public let items: [ReadingNewsItem]

    public static func decode(from data: Data) throws -> ReadingNewsPayload {
        let payload = try JSONDecoder().decode(ReadingNewsPayload.self, from: data)
        guard ReadingValidator.isValid(news: payload) else {
            throw ServiceError.invalidResponse
        }
        return payload
    }
}

public enum ReadingValidator {
    public static func isValid(list: ReadingListPayload) -> Bool {
        guard list.version == 1, list.language == "ru", !list.articles.isEmpty else { return false }
        let ids = list.articles.map(\.id)
        return Set(ids).count == ids.count && list.articles.allSatisfy { !$0.id.isEmpty && $0.version >= 1 }
    }

    public static func isValid(article: ReadingArticle) -> Bool {
        guard !article.id.isEmpty,
              article.version >= 1,
              !article.paragraphs.isEmpty,
              article.paragraphs.allSatisfy({ !$0.sentences.isEmpty }),
              article.questions.count >= 3 else {
            return false
        }
        return article.questions.allSatisfy { q in
            q.optionsZh.count >= 2 &&
            q.optionsZh.count == q.optionsRu.count &&
            (0..<q.optionsZh.count).contains(q.correctIndex) &&
            Set(q.optionsZh).count == q.optionsZh.count
        }
    }

    public static func isValid(news: ReadingNewsPayload) -> Bool {
        guard news.version == 1, news.language == "ru", !news.items.isEmpty else { return false }
        return news.items.allSatisfy { item in
            guard !item.id.isEmpty, !item.publishedDate.isEmpty, !item.sentences.isEmpty else { return false }
            if !item.isSampleExercise {
                // 非示例的真实资讯必须带有合法 https 来源链接与非空出处名称
                return item.verifiedSourceURL != nil &&
                    !item.sourceNameZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                    !item.sourceNameRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            return true
        }
    }
}

/// 绑定原文句子范围（0-based，包含起止句）
public struct ReadingSentenceRange: Codable, Equatable, Hashable, Sendable {
    public let startSentenceIndex: Int
    public let endSentenceIndex: Int

    public init(startSentenceIndex: Int, endSentenceIndex: Int) {
        let lo = max(0, min(startSentenceIndex, endSentenceIndex))
        let hi = max(lo, max(startSentenceIndex, endSentenceIndex))
        self.startSentenceIndex = lo
        self.endSentenceIndex = hi
    }

    public func contains(_ index: Int) -> Bool {
        index >= startSentenceIndex && index <= endSentenceIndex
    }
}

/// 阅读笔记：绑定文章 ID、版本、段落索引与原句范围
/// 只有明确标记为收藏摘录（isFavoriteExcerpt == true）的内容才允许持久化到 StudyRepository，
/// 其余笔记仅保存在当前会话内存。
public struct ReadingNote: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let articleID: String
    public let articleTitleZh: String
    public let articleTitleRu: String
    public let articleVersion: Int
    public let paragraphIndex: Int
    public let sentenceRange: ReadingSentenceRange
    public let excerptRu: String
    public let excerptZh: String
    public var noteText: String
    public var isFavoriteExcerpt: Bool
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        articleID: String,
        articleTitleZh: String,
        articleTitleRu: String,
        articleVersion: Int,
        paragraphIndex: Int,
        sentenceRange: ReadingSentenceRange,
        excerptRu: String,
        excerptZh: String,
        noteText: String,
        isFavoriteExcerpt: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.articleID = articleID
        self.articleTitleZh = articleTitleZh
        self.articleTitleRu = articleTitleRu
        self.articleVersion = articleVersion
        self.paragraphIndex = paragraphIndex
        self.sentenceRange = sentenceRange
        self.excerptRu = excerptRu
        self.excerptZh = excerptZh
        self.noteText = noteText
        self.isFavoriteExcerpt = isFavoriteExcerpt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func articleTitle(ru: Bool) -> String {
        ru ? articleTitleRu : articleTitleZh
    }

    /// 当原文版本升级，或绑定的段落/句号范围在最新正文中不存在时，提示定位失效
    public func isAnchorOutdated(for article: ReadingArticle) -> Bool {
        guard article.id == articleID else { return true }
        if article.version != articleVersion {
            return true
        }
        guard let paragraph = article.paragraphs.first(where: { $0.index == paragraphIndex }) else {
            return true
        }
        return sentenceRange.endSentenceIndex >= paragraph.sentences.count
    }

    /// 转换为可持久化的 StudyItem（仅当用户明确收藏摘录时使用）
    public func makeFavoriteStudyItem() -> StudyItem {
        let trimmedNote = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        let meaning = trimmedNote.isEmpty ? excerptZh : "\(excerptZh) · \(trimmedNote)"
        return StudyItem(
            id: "reading:excerpt:\(id)",
            kind: .sentence,
            russianText: RussianTextProcessor.stripAcuteAccents(from: excerptRu),
            stressedText: excerptRu,
            chineseMeaning: meaning,
            contextSentence: articleTitleZh,
            sourceArticleID: articleID,
            sourceArticleTitle: articleTitleZh,
            createdAt: createdAt
        )
    }
}

public struct ReadingJumpTarget: Equatable, Hashable, Sendable {
    public let articleID: String
    public let paragraphIndex: Int
    public let sentenceRange: ReadingSentenceRange
    public let expectedVersion: Int

    public init(articleID: String, paragraphIndex: Int, sentenceRange: ReadingSentenceRange, expectedVersion: Int) {
        self.articleID = articleID
        self.paragraphIndex = paragraphIndex
        self.sentenceRange = sentenceRange
        self.expectedVersion = expectedVersion
    }
}


public struct ReadingClozeQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let sentenceMaskedRu: String
    public let sentenceZh: String
    public let answer: String
    public let options: [String]
    public let correctIndex: Int

    public init(
        id: String,
        sentenceMaskedRu: String,
        sentenceZh: String,
        answer: String,
        options: [String],
        correctIndex: Int
    ) {
        self.id = id
        self.sentenceMaskedRu = sentenceMaskedRu
        self.sentenceZh = sentenceZh
        self.answer = answer
        self.options = options
        self.correctIndex = correctIndex
    }
}

public enum ReadingClozeBuilder {
    public static func buildQuestions(for article: ReadingArticle, count: Int = 3) -> [ReadingClozeQuestion] {
        let sentences = article.allSentences
        guard !sentences.isEmpty else { return [] }
        let keywordPool = article.keywords.map { RussianTextProcessor.stripAcuteAccents(from: $0.word) }.filter { !$0.isEmpty }
        var usedAnswers = Set<String>()
        var results: [ReadingClozeQuestion] = []

        for (sIdx, sentence) in sentences.enumerated() {
            if results.count >= count { break }
            let cleanSentence = RussianTextProcessor.stripAcuteAccents(from: sentence.ruText)
            let tokens = RussianTextProcessor.tokenize(cleanSentence).filter { $0.kind == .russianWord }
            let chosenToken = tokens.first { tok in
                let lower = tok.surface.lowercased()
                return !usedAnswers.contains(lower) && keywordPool.contains { $0.lowercased() == lower || lower.hasPrefix($0.lowercased().prefix(4)) }
            } ?? tokens.first { tok in
                let lower = tok.surface.lowercased()
                return tok.surface.count >= 4 && !usedAnswers.contains(lower)
            }
            guard let target = chosenToken else { continue }
            let answer = target.surface
            usedAnswers.insert(answer.lowercased())

            let masked: String
            if let range = cleanSentence.range(of: answer) {
                masked = cleanSentence.replacingCharacters(in: range, with: "___")
            } else {
                masked = cleanSentence + " (___)"
            }

            var distractors: [String] = []
            for kw in keywordPool {
                if kw.lowercased() != answer.lowercased() && !distractors.contains(where: { $0.lowercased() == kw.lowercased() }) {
                    distractors.append(kw)
                }
                if distractors.count == 2 { break }
            }
            for fallback in ["город", "время", "слово"] where distractors.count < 2 {
                if fallback.lowercased() != answer.lowercased() && !distractors.contains(fallback) {
                    distractors.append(fallback)
                }
            }
            var options = [answer] + distractors
            let shift = (sIdx + results.count) % options.count
            if shift > 0 {
                options = Array(options[shift...]) + Array(options[..<shift])
            }
            let correctIdx = options.firstIndex(of: answer) ?? 0
            results.append(ReadingClozeQuestion(
                id: "cloze-\(article.id)-\(results.count + 1)",
                sentenceMaskedRu: masked,
                sentenceZh: sentence.zhText,
                answer: answer,
                options: options,
                correctIndex: correctIdx
            ))
        }
        return results
    }
}


public enum NewsReadStore {
    public static let storageKey = "pangyi.news.readIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: storageKey) ?? [])
    }

    @discardableResult
    public static func markRead(_ newsID: String, defaults: UserDefaults = .standard) -> Set<String> {
        var set = load(defaults: defaults)
        set.insert(newsID)
        defaults.set(Array(set).sorted(), forKey: storageKey)
        return set
    }
}

// MARK: - Device-Only Reading Cloze Progress Persistence

public struct ReadingClozeAnswer: Codable, Equatable, Sendable {
    public let selectedIndex: Int
    public let isCorrect: Bool

    public init(selectedIndex: Int, isCorrect: Bool) {
        self.selectedIndex = selectedIndex
        self.isCorrect = isCorrect
    }
}

public enum ReadingClozeProgressStore {
    public static let storageKey = "pangyi.reading.cloze.v1"

    public static func loadAll(defaults: UserDefaults = .standard) -> [String: [String: ReadingClozeAnswer]] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: [String: ReadingClozeAnswer]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    public static func load(articleID: String, defaults: UserDefaults = .standard) -> [String: ReadingClozeAnswer] {
        loadAll(defaults: defaults)[articleID] ?? [:]
    }

    @discardableResult
    public static func record(
        articleID: String,
        clozeID: String,
        selectedIndex: Int,
        isCorrect: Bool,
        defaults: UserDefaults = .standard
    ) -> [String: ReadingClozeAnswer] {
        var all = loadAll(defaults: defaults)
        var articleMap = all[articleID] ?? [:]
        articleMap[clozeID] = ReadingClozeAnswer(selectedIndex: selectedIndex, isCorrect: isCorrect)
        all[articleID] = articleMap
        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: storageKey)
        }
        return articleMap
    }

    public static func clear(articleID: String, defaults: UserDefaults = .standard) {
        var all = loadAll(defaults: defaults)
        all.removeValue(forKey: articleID)
        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

// MARK: - Device-Only Reading Notes Persistence

public struct ReadingNoteEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let articleID: String
    public let articleTitle: String
    public let body: String
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        articleID: String,
        articleTitle: String,
        body: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.articleID = articleID
        self.articleTitle = articleTitle
        self.body = body
        self.createdAt = createdAt
    }
}

public enum ReadingNotesStore {
    public static let storageKey = "pangyi.reading.notes.v1"

    public static func load(defaults: UserDefaults = .standard) -> [ReadingNoteEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([ReadingNoteEntry].self, from: data) else {
            return []
        }
        return decoded
    }

    @discardableResult
    public static func add(
        articleID: String,
        articleTitle: String,
        body: String,
        defaults: UserDefaults = .standard
    ) -> [ReadingNoteEntry] {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return load(defaults: defaults) }
        var list = load(defaults: defaults)
        list.insert(
            ReadingNoteEntry(articleID: articleID, articleTitle: articleTitle, body: trimmed),
            at: 0
        )
        save(list, defaults: defaults)
        return list
    }

    @discardableResult
    public static func delete(id: String, defaults: UserDefaults = .standard) -> [ReadingNoteEntry] {
        var list = load(defaults: defaults)
        list.removeAll { $0.id == id }
        save(list, defaults: defaults)
        return list
    }

    public static func clearAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    private static func save(_ list: [ReadingNoteEntry], defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

public extension ReadingNotesStore {
    public static let sessionNotesStorageKey = "pangyi.reading.sessionNotes.v1"

    public static func loadReadingNotes(defaults: UserDefaults = .standard) -> [ReadingNote] {
        guard let data = defaults.data(forKey: sessionNotesStorageKey),
              let decoded = try? JSONDecoder().decode([ReadingNote].self, from: data) else {
            return []
        }
        return decoded
    }

    public static func saveReadingNotes(_ notes: [ReadingNote], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(notes) {
            defaults.set(data, forKey: sessionNotesStorageKey)
        }
    }

    public static func clearReadingNotes(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: sessionNotesStorageKey)
    }
}

// MARK: - Device-Only Reading Font Size (Small / Medium / Large) & Graded Last Article ID

public enum ReadingFontSizeOption: String, CaseIterable, Codable, Identifiable, Sendable {
    case small
    case medium
    case large

    public var id: String { rawValue }

    public var pointSize: Double {
        switch self {
        case .small: return 15
        case .medium: return 17
        case .large: return 21
        }
    }

    public func label(ru: Bool) -> String {
        switch self {
        case .small: return ru ? "Мелкий" : "小"
        case .medium: return ru ? "Средний" : "中"
        case .large: return ru ? "Крупный" : "大"
        }
    }
}

public enum ReadingFontSizeStore {
    public static let storageKey = "pangyi.reading.fontSize.v1"

    public static func load(defaults: UserDefaults = .standard) -> ReadingFontSizeOption {
        guard let raw = defaults.string(forKey: storageKey),
              let opt = ReadingFontSizeOption(rawValue: raw) else {
            return .medium
        }
        return opt
    }

    public static func save(_ option: ReadingFontSizeOption, defaults: UserDefaults = .standard) {
        defaults.set(option.rawValue, forKey: storageKey)
    }
}

public enum GradedReadingLastArticleStore {
    public static let storageKey = "pangyi.reading.graded.lastArticleID.v1"

    public static func load(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func save(_ articleID: String, defaults: UserDefaults = .standard) {
        defaults.set(articleID, forKey: storageKey)
    }
}


// MARK: - X12 Reading & Vocabulary Link

public struct ReadingVocabularyOverlap: Equatable, Sendable {
    public let uniqueWordCount: Int
    public let savedWordCount: Int

    public var coverageRatio: Double {
        guard uniqueWordCount > 0 else { return 0 }
        return Double(savedWordCount) / Double(uniqueWordCount)
    }
}

public extension ReadingArticle {
    func uniqueNormalizedRussianWords() -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for paragraph in paragraphs {
            for sentence in paragraph.sentences {
                for tok in RussianTextProcessor.extractRussianWords(from: sentence.ruText) {
                    let key = RussianTextProcessor.normalizedSearchKey(for: tok.surface)
                    if !key.isEmpty, seen.insert(key).inserted {
                        result.append(key)
                    }
                }
            }
        }
        return result
    }

    func vocabularyOverlap(with savedItems: [StudyItem]) -> ReadingVocabularyOverlap {
        let articleWords = uniqueNormalizedRussianWords()
        let savedKeys = Set(
            savedItems
                .filter { $0.kind == .word }
                .map { RussianTextProcessor.normalizedSearchKey(for: $0.lemma ?? $0.russianText) }
        )
        let hits = articleWords.filter { savedKeys.contains($0) }.count
        return ReadingVocabularyOverlap(uniqueWordCount: articleWords.count, savedWordCount: hits)
    }
}
