import Foundation

public struct WordForm: Decodable, Equatable, Sendable {
    public let surface: String
    public let label: String

    public init(surface: String, label: String) {
        self.surface = surface
        self.label = label
    }
}

public struct LexemeSource: Decodable, Equatable, Sendable {
    private let revisionURL: URL
    private let licenseURL: URL

    public init(revisionURL: URL, licenseURL: URL) {
        self.revisionURL = revisionURL
        self.licenseURL = licenseURL
    }

    public var revisionLink: URL? {
        revisionURL.scheme == "https" && revisionURL.host == "ru.wiktionary.org" ? revisionURL : nil
    }

    public var licenseLink: URL? {
        licenseURL.scheme == "https" && licenseURL.host == "creativecommons.org" ? licenseURL : nil
    }
}

public struct BilingualExample: Decodable, Equatable, Sendable {
    public let ru: String
    public let zh: String

    public init(ru: String, zh: String) {
        self.ru = ru
        self.zh = zh
    }

    public var formatted: String {
        let r = ru.trimmingCharacters(in: .whitespacesAndNewlines)
        let z = zh.trimmingCharacters(in: .whitespacesAndNewlines)
        if !r.isEmpty && !z.isEmpty { return "\(r) — \(z)" }
        return !r.isEmpty ? r : z
    }
}

public struct Lexeme: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let lemma: String
    public let stress: String?
    public let gloss: String
    public let forms: [WordForm]?
    public let examples: [String]?
    public let bilingualExamples: [BilingualExample]?
    public let source: LexemeSource?

    private enum CodingKeys: String, CodingKey {
        case id, lemma, stress, gloss, forms, examples, bilingualExamples, source
    }

    public init(
        id: String,
        lemma: String,
        stress: String? = nil,
        gloss: String,
        forms: [WordForm]? = nil,
        examples: [String]? = nil,
        source: LexemeSource? = nil,
        bilingualExamples: [BilingualExample]? = nil
    ) {
        self.id = id
        self.lemma = lemma
        self.stress = stress
        self.gloss = gloss
        self.forms = forms
        self.examples = examples
        self.bilingualExamples = bilingualExamples
        self.source = source
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.lemma = try container.decode(String.self, forKey: .lemma)
        self.stress = try container.decodeIfPresent(String.self, forKey: .stress)
        self.gloss = try container.decode(String.self, forKey: .gloss)
        self.forms = try container.decodeIfPresent([WordForm].self, forKey: .forms)
        self.source = try container.decodeIfPresent(LexemeSource.self, forKey: .source)

        var decodedBilingual = try container.decodeIfPresent([BilingualExample].self, forKey: .bilingualExamples)
        if let stringExamples = try? container.decodeIfPresent([String].self, forKey: .examples) {
            self.examples = stringExamples
        } else if let objectExamples = try? container.decodeIfPresent([BilingualExample].self, forKey: .examples) {
            let formatted = objectExamples.map(\.formatted).filter { !$0.isEmpty }
            self.examples = formatted
            if decodedBilingual == nil {
                decodedBilingual = objectExamples
            }
        } else {
            self.examples = nil
        }
        self.bilingualExamples = decodedBilingual
    }
}

public extension StudyItem {
    /// Builds a sense-specific StudyItem so polysemous entries (e.g. за́мок vs замо́к) do not collide in favorites.
    static func fromLexeme(
        _ entry: Lexeme,
        surface: String? = nil,
        contextSentence: String? = nil,
        sourceArticleID: String? = nil,
        sourceArticleTitle: String? = nil
    ) -> StudyItem {
        let trimmedID = entry.id.trimmingCharacters(in: .whitespacesAndNewlines)
        let senseID = trimmedID.isEmpty ? nil : "word:lexeme:\(trimmedID)"
        return StudyItem(
            id: senseID,
            kind: .word,
            russianText: surface ?? entry.lemma,
            stressedText: entry.stress,
            lemma: entry.lemma,
            chineseMeaning: entry.gloss,
            contextSentence: contextSentence,
            sourceArticleID: sourceArticleID,
            sourceArticleTitle: sourceArticleTitle
        )
    }
}

public struct DictionaryService: Sendable {
    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    /// Extracts only the single sentence containing `word` to minimize transmitted context scope.
    public static func minimizeContext(_ context: String?, around word: String, maxScalars: Int = 500) -> String? {
        guard let raw = context?.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping,
              !raw.isEmpty else {
            return nil
        }
        let cleanWord = RussianTextProcessor.foldYoToYe(
            RussianTextProcessor.normalizeRussianWord(word)
        )
        let sentences = sentenceSpans(in: raw)

        let chosen: String
        if !cleanWord.isEmpty,
           let matched = sentences.first(where: {
               RussianTextProcessor.foldYoToYe(
                   RussianTextProcessor.stripAcuteAccents(from: $0).lowercased()
               ).contains(cleanWord)
           }) {
            chosen = matched
        } else {
            chosen = sentences.first ?? raw
        }
        return String(chosen.unicodeScalars.prefix(max(1, maxScalars)))
    }

    /// Keeps the closing punctuation so a one-sentence lookup still forwards the original sentence.
    private static func sentenceSpans(in text: String) -> [String] {
        var sentences: [String] = []
        var current = ""
        for character in text {
            current.append(character)
            if ".!?\n;".contains(character) {
                let piece = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !piece.isEmpty { sentences.append(piece) }
                current = ""
            }
        }
        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { sentences.append(tail) }
        return sentences
    }

    public func lookup(_ query: String, context: String? = nil) async throws -> [Lexeme] {
        let input = RussianTextProcessor.stripAcuteAccents(from: query)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard !input.isEmpty, input.unicodeScalars.count <= 120 else {
            throw ServiceError.invalidInput
        }
        let boundedContext = Self.minimizeContext(context, around: input, maxScalars: 500)
        let result: Lookup = try await api.post(
            "lookup",
            payload: Request(query: input, context: boundedContext)
        )
        return result.entries
    }

    private struct Request: Encodable {
        let query: String
        let context: String?
    }

    private struct Lookup: Decodable {
        let entries: [Lexeme]
    }
}

/// Session-only in-memory dictionary cache with in-flight request coalescing (no disk persistence).
public actor DictionaryLookupSession {
    public typealias Fetcher = @Sendable (_ query: String, _ context: String?) async throws -> [Lexeme]

    private struct CacheKey: Hashable {
        let normalizedQuery: String
        let normalizedContext: String
    }

    private let fetcher: Fetcher
    private var cache: [CacheKey: [Lexeme]] = [:]
    private var cacheOrder: [CacheKey] = []
    private var inFlight: [CacheKey: Task<[Lexeme], Error>] = [:]
    private let maxEntries: Int

    public init(api: APIClient, maxEntries: Int = 120) {
        let service = DictionaryService(api: api)
        self.fetcher = { query, context in
            try await service.lookup(query, context: context)
        }
        self.maxEntries = max(1, maxEntries)
    }

    public init(maxEntries: Int = 120, fetcher: @escaping Fetcher) {
        self.fetcher = fetcher
        self.maxEntries = max(1, maxEntries)
    }

    public var cachedCount: Int {
        cache.count
    }

    public func clearCache() {
        cache.removeAll()
        cacheOrder.removeAll()
        for task in inFlight.values {
            task.cancel()
        }
        inFlight.removeAll()
    }

    /// 稳定排序词典结果：精确匹配归一化词元优先，其次前缀匹配，其余保持服务端原始顺序
    public static func rankEntries(_ entries: [Lexeme], for query: String) -> [Lexeme] {
        let targetKey = RussianTextProcessor.normalizedSearchKey(for: query)
        guard !targetKey.isEmpty, entries.count > 1 else { return entries }
        return entries.enumerated().sorted { lhs, rhs in
            let lKey = RussianTextProcessor.normalizedSearchKey(for: lhs.element.lemma)
            let rKey = RussianTextProcessor.normalizedSearchKey(for: rhs.element.lemma)
            let lScore = lKey == targetKey ? 0 : (lKey.hasPrefix(targetKey) ? 1 : 2)
            let rScore = rKey == targetKey ? 0 : (rKey.hasPrefix(targetKey) ? 1 : 2)
            if lScore != rScore { return lScore < rScore }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    public func lookup(_ query: String, context: String? = nil) async throws -> [Lexeme] {
        let cleanQuery = RussianTextProcessor.stripAcuteAccents(from: query)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard !cleanQuery.isEmpty, cleanQuery.unicodeScalars.count <= 120 else {
            throw ServiceError.invalidInput
        }
        let boundedContext = DictionaryService.minimizeContext(context, around: cleanQuery, maxScalars: 500)
        let key = CacheKey(
            normalizedQuery: RussianTextProcessor.normalizedSearchKey(for: cleanQuery),
            normalizedContext: boundedContext ?? ""
        )

        if let cached = cache[key] {
            if let idx = cacheOrder.firstIndex(of: key) {
                cacheOrder.remove(at: idx)
            }
            cacheOrder.append(key)
            return cached
        }

        if let existingTask = inFlight[key] {
            return try await existingTask.value
        }

        let fetch = fetcher
        let task = Task<[Lexeme], Error> {
            try await fetch(cleanQuery, boundedContext)
        }
        inFlight[key] = task

        do {
            let entries = Self.rankEntries(try await task.value, for: cleanQuery)
            inFlight[key] = nil
            if cache[key] == nil, cacheOrder.count >= maxEntries, let evicted = cacheOrder.first {
                cacheOrder.removeFirst()
                cache.removeValue(forKey: evicted)
            }
            cache[key] = entries
            cacheOrder.append(key)
            return entries
        } catch {
            inFlight[key] = nil
            throw error
        }
    }
}
