import Foundation

public struct WordForm: Decodable, Sendable {
    public let surface: String
    public let label: String
}

public struct Lexeme: Decodable, Identifiable, Sendable {
    public let id: String
    public let lemma: String
    public let stress: String?
    public let gloss: String
    public let forms: [WordForm]?
    public let examples: [String]?
}

public struct DictionaryService: Sendable {
    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func lookup(_ query: String) async throws -> [Lexeme] {
        let input = query.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard !input.isEmpty, input.unicodeScalars.count <= 120 else {
            throw ServiceError.invalidInput
        }
        let result: Lookup = try await api.post("lookup", payload: ["query": input])
        return result.entries
    }

    private struct Lookup: Decodable {
        let entries: [Lexeme]
    }
}
