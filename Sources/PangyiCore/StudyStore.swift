import Foundation

public struct StudyItem: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case word
        case sentence
    }

    public let id: String
    public let kind: Kind
    public let russianText: String
    public let stressedText: String?
    public let lemma: String?
    public let chineseMeaning: String
    public let contextSentence: String?
    public let sourceArticleID: String?
    public let sourceArticleTitle: String?
    public let createdAt: Date
    public var reviewState: ReviewState

    public init(
        id: String? = nil,
        kind: Kind,
        russianText: String,
        stressedText: String? = nil,
        lemma: String? = nil,
        chineseMeaning: String,
        contextSentence: String? = nil,
        sourceArticleID: String? = nil,
        sourceArticleTitle: String? = nil,
        createdAt: Date = Date(),
        reviewState: ReviewState? = nil
    ) {
        let cleanRussian = russianText.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedKey = RussianTextProcessor.foldYoToYe(
            RussianTextProcessor.normalizeRussianWord(cleanRussian)
        )
        self.id = id ?? "\(kind.rawValue):\(normalizedKey)"
        self.kind = kind
        self.russianText = cleanRussian
        self.stressedText = stressedText
        self.lemma = lemma
        self.chineseMeaning = chineseMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
        self.contextSentence = contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.sourceArticleID = sourceArticleID?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.sourceArticleTitle = sourceArticleTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.createdAt = createdAt
        self.reviewState = reviewState ?? ReviewState(dueAt: createdAt, streak: 0)
    }

    public func isDue(at date: Date = Date()) -> Bool {
        reviewState.dueAt <= date
    }
}

public struct SessionHistoryEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sourceText: String
    public let translatedText: String
    public let sourceLanguage: Language
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        sourceText: String,
        translatedText: String,
        sourceLanguage: Language,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.sourceLanguage = sourceLanguage
        self.createdAt = createdAt
    }

    public var russianText: String {
        sourceLanguage == .russian ? sourceText : translatedText
    }

    public var chineseText: String {
        sourceLanguage == .chinese ? sourceText : translatedText
    }
}

public protocol StudyPersistence: Sendable {
    func loadItems() -> [StudyItem]
    func saveItems(_ items: [StudyItem])
}

public final class InMemoryStudyPersistence: StudyPersistence, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [StudyItem]

    public init(initialItems: [StudyItem] = []) {
        self.storage = initialItems
    }

    public func loadItems() -> [StudyItem] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    public func saveItems(_ items: [StudyItem]) {
        lock.lock()
        defer { lock.unlock() }
        storage = items
    }
}

public final class FileStudyPersistence: StudyPersistence, @unchecked Sendable {
    private let fileURL: URL
    private let lock = NSLock()

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.fileURL = base
                .appendingPathComponent("Pangyi", isDirectory: true)
                .appendingPathComponent("favorites.json", isDirectory: false)
        }
    }

    public func loadItems() -> [StudyItem] {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([StudyItem].self, from: data)) ?? []
    }

    public func saveItems(_ items: [StudyItem]) {
        lock.lock()
        defer { lock.unlock() }
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(items) else { return }
        #if os(iOS)
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        #else
        try? data.write(to: fileURL, options: [.atomic])
        #endif
    }
}

public final class StudyRepository: @unchecked Sendable {
    private let persistence: StudyPersistence
    private let lock = NSLock()
    private var items: [StudyItem]
    private var sessionHistory: [SessionHistoryEntry] = []

    public init(persistence: StudyPersistence = FileStudyPersistence()) {
        self.persistence = persistence
        self.items = persistence.loadItems()
    }

    public func allItems() -> [StudyItem] {
        lock.lock()
        defer { lock.unlock() }
        return items.sorted { $0.createdAt > $1.createdAt }
    }

    public func dueItems(at date: Date = Date()) -> [StudyItem] {
        lock.lock()
        defer { lock.unlock() }
        return items
            .filter { $0.isDue(at: date) }
            .sorted { $0.reviewState.dueAt < $1.reviewState.dueAt }
    }

    public func contains(id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return items.contains { $0.id == id }
    }

    @discardableResult
    public func toggleFavorite(_ candidate: StudyItem) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let idx = items.firstIndex(where: { $0.id == candidate.id }) {
            items.remove(at: idx)
            persistence.saveItems(items)
            return false
        } else {
            items.insert(candidate, at: 0)
            persistence.saveItems(items)
            return true
        }
    }

    public func upsertFavorite(_ candidate: StudyItem) {
        lock.lock()
        defer { lock.unlock() }
        if let idx = items.firstIndex(where: { $0.id == candidate.id }) {
            var preserved = candidate
            preserved.reviewState = items[idx].reviewState
            items[idx] = preserved
        } else {
            items.insert(candidate, at: 0)
        }
        persistence.saveItems(items)
    }

    /// Merges a synced `StudyItem` without discarding remote SRS progress.
    /// Keeps the highest review streak and latest due date, and fills missing stress/gloss/context.
    /// Returns `true` if a new item was inserted, or `false` if an existing item was merged in place.
    @discardableResult
    public func mergeSyncedItem(_ candidate: StudyItem) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let candidateWordKey = (candidate.lemma ?? candidate.russianText)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let existingIdx = items.firstIndex { existing in
            if existing.id == candidate.id { return true }
            if existing.kind == .word && candidate.kind == .word && !candidateWordKey.isEmpty {
                let existingKey = (existing.lemma ?? existing.russianText)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                return existingKey == candidateWordKey
            }
            return false
        }
        if let idx = existingIdx {
            let cur = items[idx]
            let mergedStreak = max(cur.reviewState.streak, candidate.reviewState.streak)
            let mergedDueAt = max(cur.reviewState.dueAt, candidate.reviewState.dueAt)
            let mergedStress = (cur.stressedText?.isEmpty == false) ? cur.stressedText : candidate.stressedText
            let mergedGloss = cur.chineseMeaning.isEmpty ? candidate.chineseMeaning : cur.chineseMeaning
            let mergedContext = (cur.contextSentence?.isEmpty == false) ? cur.contextSentence : candidate.contextSentence
            items[idx] = StudyItem(
                id: cur.id,
                kind: cur.kind,
                russianText: cur.russianText,
                stressedText: mergedStress,
                lemma: cur.lemma ?? candidate.lemma,
                chineseMeaning: mergedGloss,
                contextSentence: mergedContext,
                sourceArticleID: cur.sourceArticleID ?? candidate.sourceArticleID,
                sourceArticleTitle: cur.sourceArticleTitle ?? candidate.sourceArticleTitle,
                createdAt: cur.createdAt,
                reviewState: ReviewState(dueAt: mergedDueAt, streak: mergedStreak)
            )
            persistence.saveItems(items)
            return false
        } else {
            items.insert(candidate, at: 0)
            persistence.saveItems(items)
            return true
        }
    }

    public func removeItems(ids: Set<String>) {
        lock.lock()
        defer { lock.unlock() }
        items.removeAll { ids.contains($0.id) }
        persistence.saveItems(items)
    }

    public func recordReview(id: String, remembered: Bool, at date: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].reviewState = items[idx].reviewState.rated(remembered: remembered, at: date)
        persistence.saveItems(items)
    }

    public func clearAllFavorites() {
        lock.lock()
        defer { lock.unlock() }
        items.removeAll()
        persistence.saveItems(items)
    }

    // 仅驻留内存的会话翻译记录（不落盘，保护隐私）
    public func appendSessionHistory(_ entry: SessionHistoryEntry) {
        lock.lock()
        defer { lock.unlock() }
        if sessionHistory.first?.sourceText == entry.sourceText,
           sessionHistory.first?.translatedText == entry.translatedText {
            return
        }
        sessionHistory.insert(entry, at: 0)
        if sessionHistory.count > 30 {
            sessionHistory.removeLast(sessionHistory.count - 30)
        }
    }

    public func recentSessionHistory() -> [SessionHistoryEntry] {
        lock.lock()
        defer { lock.unlock() }
        return sessionHistory
    }

    public func clearSessionHistory() {
        lock.lock()
        defer { lock.unlock() }
        sessionHistory.removeAll()
    }
}


// MARK: - Device-Only Lookup History (Max 40, Newest First)

public struct LookupHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let lemma: String
    public let chineseMeaning: String
    public let lookedUpAt: Date

    public init(id: String? = nil, lemma: String, chineseMeaning: String, lookedUpAt: Date = Date()) {
        let clean = lemma.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id ?? RussianTextProcessor.normalizeRussianWord(clean)
        self.lemma = clean
        self.chineseMeaning = chineseMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
        self.lookedUpAt = lookedUpAt
    }
}

public enum LookupHistoryStore {
    public static let storageKey = "pangyi.lookup.history.v1"
    public static let maxEntries = 40

    public static func load(defaults: UserDefaults = .standard) -> [LookupHistoryEntry] {
        guard let data = defaults.data(forKey: storageKey) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([LookupHistoryEntry].self, from: data)) ?? []
    }

    @discardableResult
    public static func record(
        lemma: String,
        chineseMeaning: String,
        at date: Date = Date(),
        defaults: UserDefaults = .standard
    ) -> [LookupHistoryEntry] {
        let cleanLemma = lemma.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanZh = chineseMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanLemma.isEmpty else { return load(defaults: defaults) }
        var list = load(defaults: defaults)
        let entry = LookupHistoryEntry(lemma: cleanLemma, chineseMeaning: cleanZh, lookedUpAt: date)
        list.removeAll { $0.id == entry.id }
        list.insert(entry, at: 0)
        if list.count > maxEntries {
            list = Array(list.prefix(maxEntries))
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(list) {
            defaults.set(data, forKey: storageKey)
        }
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
