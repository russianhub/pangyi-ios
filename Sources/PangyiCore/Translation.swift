import Foundation

public enum Language: String, Codable, Sendable {
    case chinese = "zh-Hans"
    case russian = "ru"

    public var opposite: Language { self == .chinese ? .russian : .chinese }
}

public struct Translation: Decodable, Equatable, Sendable {
    public let translation: String
}

public struct TranslationService: Sendable {
    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func translate(_ text: String, from source: Language) async throws -> Translation {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, input.unicodeScalars.count <= 300 else {
            throw ServiceError.invalidInput
        }
        let result: Translation = try await api.post(
            "translate",
            payload: Request(text: input, source: source, target: source.opposite)
        )
        guard !result.translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ServiceError.invalidResponse
        }
        return result
    }

    private struct Request: Encodable {
        let text: String
        let source: Language
        let target: Language
    }
}
