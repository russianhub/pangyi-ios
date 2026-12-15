import Foundation

public enum RussianLetterCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case vowel
    case consonant
    case sign

    public func title(ru: Bool) -> String {
        switch self {
        case .vowel:
            return ru ? "Гласный" : "元音"
        case .consonant:
            return ru ? "Согласный" : "辅音"
        case .sign:
            return ru ? "Знак" : "符号"
        }
    }

    public func pluralTitle(ru: Bool) -> String {
        switch self {
        case .vowel:
            return ru ? "Гласные" : "元音"
        case .consonant:
            return ru ? "Согласные" : "辅音"
        case .sign:
            return ru ? "Знаки" : "符号"
        }
    }
}

public enum AlphabetFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all
    case vowel
    case consonant
    case sign

    public var id: String { rawValue }

    public var category: RussianLetterCategory? {
        switch self {
        case .all:
            return nil
        case .vowel:
            return .vowel
        case .consonant:
            return .consonant
        case .sign:
            return .sign
        }
    }

    public func title(ru: Bool) -> String {
        switch self {
        case .all:
            return ru ? "Все" : "全部"
        case .vowel:
            return ru ? "Гласные" : "元音"
        case .consonant:
            return ru ? "Согласные" : "辅音"
        case .sign:
            return ru ? "Знаки" : "符号"
        }
    }
}

public struct RussianAlphabetExample: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let word: String
    public let stressedWord: String
    public let transcription: String
    public let meaningZh: String
    public let meaningRu: String

    public init(
        id: String,
        word: String,
        stressedWord: String,
        transcription: String,
        meaningZh: String,
        meaningRu: String
    ) {
        self.id = id
        self.word = word
        self.stressedWord = stressedWord
        self.transcription = transcription
        self.meaningZh = meaningZh
        self.meaningRu = meaningRu
    }

    public func localizedMeaning(ru: Bool) -> String {
        ru ? meaningRu : meaningZh
    }
}

public struct RussianLetter: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let order: Int
    public let uppercase: String
    public let lowercase: String
    public let category: RussianLetterCategory
    public let nameRu: String
    public let nameZh: String
    public let ipa: String
    public let pronunciationZh: String
    public let pronunciationRu: String
    public let mouthTipZh: String
    public let mouthTipRu: String
    public let specialNoteZh: String?
    public let specialNoteRu: String?
    public let audioText: String
    public let canStartNativeWord: Bool
    public let examples: [RussianAlphabetExample]

    public init(
        id: String,
        order: Int,
        uppercase: String,
        lowercase: String,
        category: RussianLetterCategory,
        nameRu: String,
        nameZh: String,
        ipa: String,
        pronunciationZh: String,
        pronunciationRu: String,
        mouthTipZh: String,
        mouthTipRu: String,
        specialNoteZh: String? = nil,
        specialNoteRu: String? = nil,
        audioText: String,
        canStartNativeWord: Bool = true,
        examples: [RussianAlphabetExample]
    ) {
        self.id = id
        self.order = order
        self.uppercase = uppercase
        self.lowercase = lowercase
        self.category = category
        self.nameRu = nameRu
        self.nameZh = nameZh
        self.ipa = ipa
        self.pronunciationZh = pronunciationZh
        self.pronunciationRu = pronunciationRu
        self.mouthTipZh = mouthTipZh
        self.mouthTipRu = mouthTipRu
        self.specialNoteZh = specialNoteZh
        self.specialNoteRu = specialNoteRu
        self.audioText = audioText
        self.canStartNativeWord = canStartNativeWord
        self.examples = examples
    }

    public var displayPair: String {
        "\(uppercase) \(lowercase)"
    }

    public var isSilentSign: Bool {
        category == .sign
    }

    public func localizedPronunciation(ru: Bool) -> String {
        ru ? pronunciationRu : pronunciationZh
    }

    public func localizedMouthTip(ru: Bool) -> String {
        ru ? mouthTipRu : mouthTipZh
    }

    public func localizedSpecialNote(ru: Bool) -> String? {
        ru ? specialNoteRu : specialNoteZh
    }

    public func localizedLetterName(ru: Bool) -> String {
        ru ? nameRu : nameZh
    }
}

public struct RussianAlphabetDataset: Codable, Hashable, Sendable {
    public let version: Int
    public let language: String
    public let letters: [RussianLetter]

    public init(version: Int = 1, language: String = "ru", letters: [RussianLetter]) {
        self.version = version
        self.language = language
        self.letters = letters
    }
}

public struct AlphabetProgress: Hashable, Sendable {
    public let masteredCount: Int
    public let totalCount: Int
    public let masteredVowels: Int
    public let totalVowels: Int
    public let masteredConsonants: Int
    public let totalConsonants: Int
    public let masteredSigns: Int
    public let totalSigns: Int

    public var completionFraction: Double {
        guard totalCount > 0 else { return 0 }
        return min(max(Double(masteredCount) / Double(totalCount), 0), 1)
    }

    public var completionPercentage: Int {
        Int((completionFraction * 100).rounded())
    }

    public var isCompleted: Bool {
        totalCount > 0 && masteredCount >= totalCount
    }

    public init(
        masteredCount: Int,
        totalCount: Int,
        masteredVowels: Int,
        totalVowels: Int,
        masteredConsonants: Int,
        totalConsonants: Int,
        masteredSigns: Int,
        totalSigns: Int
    ) {
        self.masteredCount = masteredCount
        self.totalCount = totalCount
        self.masteredVowels = masteredVowels
        self.totalVowels = totalVowels
        self.masteredConsonants = masteredConsonants
        self.totalConsonants = totalConsonants
        self.masteredSigns = masteredSigns
        self.totalSigns = totalSigns
    }
}

public enum RussianAlphabet {
    public static let stressMark: Character = "\u{0301}"
    public static let stressMarkScalar = "\u{0301}"

    public static let canonicalUppercaseOrder: [String] = [
        "А", "Б", "В", "Г", "Д", "Е", "Ё", "Ж", "З", "И", "Й",
        "К", "Л", "М", "Н", "О", "П", "Р", "С", "Т", "У", "Ф",
        "Х", "Ц", "Ч", "Ш", "Щ", "Ъ", "Ы", "Ь", "Э", "Ю", "Я"
    ]

    public static func decode(from data: Data) throws -> [RussianLetter] {
        let decoder = JSONDecoder()
        if let dataset = try? decoder.decode(RussianAlphabetDataset.self, from: data) {
            return dataset.letters.sorted { $0.order < $1.order }
        }
        let array = try decoder.decode([RussianLetter].self, from: data)
        return array.sorted { $0.order < $1.order }
    }

    public static func filter(
        _ letters: [RussianLetter],
        by filter: AlphabetFilter
    ) -> [RussianLetter] {
        guard let category = filter.category else {
            return letters
        }
        return letters.filter { $0.category == category }
    }

    public static func count(
        in letters: [RussianLetter],
        for filter: AlphabetFilter
    ) -> Int {
        self.filter(letters, by: filter).count
    }

    public static func previousLetter(
        before letter: RussianLetter,
        in letters: [RussianLetter]
    ) -> RussianLetter? {
        guard let index = letters.firstIndex(where: { $0.id == letter.id }),
              index > letters.startIndex else {
            return nil
        }
        return letters[letters.index(before: index)]
    }

    public static func nextLetter(
        after letter: RussianLetter,
        in letters: [RussianLetter]
    ) -> RussianLetter? {
        guard let index = letters.firstIndex(where: { $0.id == letter.id }) else {
            return nil
        }
        let nextIndex = letters.index(after: index)
        guard nextIndex < letters.endIndex else {
            return nil
        }
        return letters[nextIndex]
    }

    public static func continueLearningLetter(
        in letters: [RussianLetter],
        masteredIDs: Set<String>,
        lastViewedID: String? = nil
    ) -> RussianLetter? {
        guard !letters.isEmpty else { return nil }
        if let lastViewedID,
           !masteredIDs.contains(lastViewedID),
           let resume = letters.first(where: { $0.id == lastViewedID }) {
            return resume
        }
        if let firstUnmastered = letters.first(where: { !masteredIDs.contains($0.id) }) {
            return firstUnmastered
        }
        return letters.first
    }

    public static func progress(
        for letters: [RussianLetter],
        masteredIDs: Set<String>
    ) -> AlphabetProgress {
        var masteredVowels = 0
        var totalVowels = 0
        var masteredConsonants = 0
        var totalConsonants = 0
        var masteredSigns = 0
        var totalSigns = 0

        for letter in letters {
            let isMastered = masteredIDs.contains(letter.id)
            switch letter.category {
            case .vowel:
                totalVowels += 1
                if isMastered { masteredVowels += 1 }
            case .consonant:
                totalConsonants += 1
                if isMastered { masteredConsonants += 1 }
            case .sign:
                totalSigns += 1
                if isMastered { masteredSigns += 1 }
            }
        }

        return AlphabetProgress(
            masteredCount: masteredVowels + masteredConsonants + masteredSigns,
            totalCount: letters.count,
            masteredVowels: masteredVowels,
            totalVowels: totalVowels,
            masteredConsonants: masteredConsonants,
            totalConsonants: totalConsonants,
            masteredSigns: masteredSigns,
            totalSigns: totalSigns
        )
    }

    public static func stripStressMarks(_ text: String) -> String {
        RussianTextProcessor.stripAcuteAccents(from: text)
    }

    public static func containsStressIndicator(_ stressedWord: String) -> Bool {
        stressedWord.unicodeScalars.contains(where: { $0.value == 0x0301 })
            || stressedWord.contains("ё")
            || stressedWord.contains("Ё")
    }
}
