import Foundation

public enum WordBookDecodeError: Error, LocalizedError, Equatable, Sendable {
    case invalidVersion(Int)
    case emptyLanguage
    case emptyBooks
    case emptyBookField(bookID: String, field: String)
    case duplicateBookID(String)
    case emptyBookWords(bookID: String)
    case emptyWordField(wordID: String, field: String)
    case duplicateWordID(String)
    case stressedLemmaMismatch(wordID: String, lemma: String, stressed: String)

    public var errorDescription: String? {
        switch self {
        case .invalidVersion(let version):
            return "Invalid wordbook dataset version: \(version)"
        case .emptyLanguage:
            return "Wordbook dataset language must not be empty."
        case .emptyBooks:
            return "Wordbook dataset must contain at least one book."
        case .emptyBookField(let bookID, let field):
            return "Book '\(bookID)' has empty required field '\(field)'."
        case .duplicateBookID(let bookID):
            return "Duplicate wordbook ID: '\(bookID)'."
        case .emptyBookWords(let bookID):
            return "Wordbook '\(bookID)' must contain at least one word."
        case .emptyWordField(let wordID, let field):
            return "Word '\(wordID)' has empty required field '\(field)'."
        case .duplicateWordID(let wordID):
            return "Duplicate word ID across dataset: '\(wordID)'."
        case .stressedLemmaMismatch(let wordID, let lemma, let stressed):
            return "Word '\(wordID)' stressed form '\(stressed)' does not match lemma '\(lemma)'."
        }
    }
}

public struct WordEntry: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let lemma: String
    public let stressed: String
    public let posZh: String
    public let posRu: String
    public let meaningZh: String
    public let exampleRu: String
    public let exampleZh: String

    public init(
        id: String,
        lemma: String,
        stressed: String,
        posZh: String,
        posRu: String,
        meaningZh: String,
        exampleRu: String,
        exampleZh: String
    ) {
        self.id = id
        self.lemma = lemma
        self.stressed = stressed
        self.posZh = posZh
        self.posRu = posRu
        self.meaningZh = meaningZh
        self.exampleRu = exampleRu
        self.exampleZh = exampleZh
    }

    public func localizedPos(ru: Bool) -> String {
        ru ? posRu : posZh
    }

    public func makeStudyItem() -> StudyItem {
        StudyItem(
            kind: .word,
            russianText: lemma,
            stressedText: stressed,
            lemma: lemma,
            chineseMeaning: meaningZh,
            contextSentence: exampleRu
        )
    }
}

public struct WordBook: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let level: String
    public let words: [WordEntry]

    public init(
        id: String,
        titleZh: String,
        titleRu: String,
        level: String,
        words: [WordEntry]
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.level = level
        self.words = words
    }

    public var wordCount: Int {
        words.count
    }

    public func localizedTitle(ru: Bool) -> String {
        ru ? titleRu : titleZh
    }
}

public struct WordBookDataset: Codable, Hashable, Sendable {
    public let version: Int
    public let language: String
    public let books: [WordBook]

    public init(version: Int = 1, language: String = "ru", books: [WordBook]) {
        self.version = version
        self.language = language
        self.books = books
    }

    public static func decode(from data: Data) throws -> WordBookDataset {
        let decoder = JSONDecoder()
        let dataset = try decoder.decode(WordBookDataset.self, from: data)
        try validate(dataset)
        return dataset
    }

    private static func validate(_ dataset: WordBookDataset) throws {
        guard dataset.version == 1 else {
            throw WordBookDecodeError.invalidVersion(dataset.version)
        }
        guard !dataset.language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WordBookDecodeError.emptyLanguage
        }
        guard !dataset.books.isEmpty else {
            throw WordBookDecodeError.emptyBooks
        }

        var seenBookIDs = Set<String>()
        var seenWordIDs = Set<String>()

        for book in dataset.books {
            let trimmedBookID = book.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedBookID.isEmpty else {
                throw WordBookDecodeError.emptyBookField(bookID: book.id, field: "id")
            }
            guard seenBookIDs.insert(trimmedBookID).inserted else {
                throw WordBookDecodeError.duplicateBookID(trimmedBookID)
            }
            guard !book.titleZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw WordBookDecodeError.emptyBookField(bookID: trimmedBookID, field: "titleZh")
            }
            guard !book.titleRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw WordBookDecodeError.emptyBookField(bookID: trimmedBookID, field: "titleRu")
            }
            guard !book.level.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw WordBookDecodeError.emptyBookField(bookID: trimmedBookID, field: "level")
            }
            guard !book.words.isEmpty else {
                throw WordBookDecodeError.emptyBookWords(bookID: trimmedBookID)
            }

            for word in book.words {
                let trimmedWordID = word.id.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedWordID.isEmpty else {
                    throw WordBookDecodeError.emptyWordField(wordID: word.id, field: "id")
                }
                guard seenWordIDs.insert(trimmedWordID).inserted else {
                    throw WordBookDecodeError.duplicateWordID(trimmedWordID)
                }

                let requiredFields: [(String, String)] = [
                    ("lemma", word.lemma),
                    ("stressed", word.stressed),
                    ("posZh", word.posZh),
                    ("posRu", word.posRu),
                    ("meaningZh", word.meaningZh),
                    ("exampleRu", word.exampleRu),
                    ("exampleZh", word.exampleZh)
                ]
                for (fieldName, value) in requiredFields {
                    guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw WordBookDecodeError.emptyWordField(wordID: trimmedWordID, field: fieldName)
                    }
                }

                let normalizedLemma = WordBookShelfHelper.normalizeForComparison(word.lemma)
                let normalizedStressed = WordBookShelfHelper.normalizeForComparison(word.stressed)
                guard normalizedLemma == normalizedStressed else {
                    throw WordBookDecodeError.stressedLemmaMismatch(
                        wordID: trimmedWordID,
                        lemma: word.lemma,
                        stressed: word.stressed
                    )
                }
            }
        }
    }
}

public enum WordBookShelfHelper {
    public static func normalizeForComparison(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return RussianTextProcessor.normalizeRussianWord(trimmed)
    }

    public static func isSpellingMatch(input: String, expectedLemma: String) -> Bool {
        let normalizedInput = normalizeForComparison(input)
        let normalizedExpected = normalizeForComparison(expectedLemma)
        guard !normalizedInput.isEmpty, !normalizedExpected.isEmpty else { return false }
        return normalizedInput == normalizedExpected
    }

    public static func filterBooks(
        _ books: [WordBook],
        query: String,
        themeID: String? = nil
    ) -> [WordBook] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return books.filter { book in
            if let themeID, !themeID.isEmpty, book.id != themeID {
                return false
            }
            guard !trimmedQuery.isEmpty else { return true }
            if book.id.lowercased().contains(trimmedQuery)
                || book.titleZh.lowercased().contains(trimmedQuery)
                || book.titleRu.lowercased().contains(trimmedQuery)
                || book.level.lowercased().contains(trimmedQuery) {
                return true
            }
            return book.words.contains { word in
                word.lemma.lowercased().contains(trimmedQuery)
                    || word.meaningZh.lowercased().contains(trimmedQuery)
            }
        }
    }
}


// MARK: - X09 Custom WordBook Deck Management

public struct CustomWordBookDeck: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public var title: String
    public var wordIDs: [String]
    public let createdAt: Date

    public init(id: String = UUID().uuidString, title: String, wordIDs: [String] = [], createdAt: Date = Date()) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        self.wordIDs = wordIDs.filter { !$0.isEmpty && seen.insert($0).inserted }
        self.createdAt = createdAt
    }
}

public enum CustomWordBookStore {
    public static let storageKey = "pangyi.wordbooks.customDecks.v1"
    public static let maxDecks = 20

    public static func load(defaults: UserDefaults = .standard) -> [CustomWordBookDeck] {
        guard let data = defaults.data(forKey: storageKey),
              let decks = try? JSONDecoder().decode([CustomWordBookDeck].self, from: data) else {
            return []
        }
        return decks
    }

    public static func save(_ decks: [CustomWordBookDeck], defaults: UserDefaults = .standard) {
        let trimmed = Array(decks.prefix(maxDecks))
        guard let data = try? JSONEncoder().encode(trimmed) else { return }
        defaults.set(data, forKey: storageKey)
    }

    @discardableResult
    public static func upsert(_ deck: CustomWordBookDeck, defaults: UserDefaults = .standard) -> [CustomWordBookDeck] {
        guard !deck.title.isEmpty else { return load(defaults: defaults) }
        var decks = load(defaults: defaults)
        if let idx = decks.firstIndex(where: { $0.id == deck.id }) {
            decks[idx] = deck
        } else {
            decks.insert(deck, at: 0)
        }
        save(decks, defaults: defaults)
        return load(defaults: defaults)
    }

    @discardableResult
    public static func remove(id: String, defaults: UserDefaults = .standard) -> [CustomWordBookDeck] {
        var decks = load(defaults: defaults)
        decks.removeAll { $0.id == id }
        save(decks, defaults: defaults)
        return decks
    }
}

public extension WordBookShelfHelper {
    static func masteryRatio(knownWordIDs: Set<String>, in book: WordBook) -> Double {
        guard !book.words.isEmpty else { return 0 }
        let hit = book.words.filter { knownWordIDs.contains($0.id) }.count
        return Double(hit) / Double(book.words.count)
    }
}
