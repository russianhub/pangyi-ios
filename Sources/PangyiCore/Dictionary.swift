import Foundation

public struct WordForm: Decodable, Sendable {
    public let surface: String
    public let label: String
}

public struct LexemeSource: Decodable, Sendable {
    private let revisionURL: URL
    private let licenseURL: URL

    public var revisionLink: URL? {
        revisionURL.scheme == "https" && revisionURL.host == "ru.wiktionary.org" ? revisionURL : nil
    }

    public var licenseLink: URL? {
        licenseURL.scheme == "https" && licenseURL.host == "creativecommons.org" ? licenseURL : nil
    }
}

public struct Lexeme: Decodable, Identifiable, Sendable {
    public let id: String
    public let lemma: String
    public let stress: String?
    public let gloss: String
    public let forms: [WordForm]?
    public let examples: [String]?
    public let source: LexemeSource?
}

public struct DictionaryService: Sendable {
    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func lookup(_ query: String, context: String? = nil) async throws -> [Lexeme] {
        let input = RussianTextProcessor.stripAcuteAccents(from: query)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard !input.isEmpty, input.unicodeScalars.count <= 120 else {
            throw ServiceError.invalidInput
        }
        let cleanContext = context?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        let boundedContext: String? = cleanContext.flatMap { value in
            value.isEmpty ? nil : String(value.unicodeScalars.prefix(500))
        }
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
