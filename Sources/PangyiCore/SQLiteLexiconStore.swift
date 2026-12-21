import Foundation
#if canImport(SQLite3)
import SQLite3
#endif

/// Metadata stored inside a prebuilt Pangyi read-only SQLite lexicon database.
public struct SQLiteLexiconMetadata: Equatable, Sendable {
    public let entryCount: Int
    public let stressCoveragePct: Double
    public let formCoveragePct: Double
    public let license: String
    public let attribution: String
    public let updatedAt: String
}

/// Zero-dependency read-only SQLite query engine backed by Apple's native `libsqlite3`.
/// Designed to scale offline Russian⇄Chinese lookup cleanly to 200,000+ entries with
/// minimal RAM overhead, Chinese-first ranking, and instant indexed form retrieval.
public final class SQLiteLexiconStore: @unchecked Sendable {
    private let lock = NSLock()
    #if canImport(SQLite3)
    private var db: OpaquePointer?
    private let hasEntryIdFormIndex: Bool
    #endif
    public let databaseURL: URL

    public init?(databaseURL: URL) {
        self.databaseURL = databaseURL
        #if canImport(SQLite3)
        guard FileManager.default.fileExists(atPath: databaseURL.path) else { return nil }
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        let status = sqlite3_open_v2(databaseURL.path, &handle, flags, nil)
        guard status == SQLITE_OK, let opened = handle else {
            if let handle { sqlite3_close(handle) }
            return nil
        }
        self.db = opened
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: databaseURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        self.hasEntryIdFormIndex = Self.detectFormsEntryIdIndex(db: opened) || fileSize < 5_000_000
        #else
        return nil
        #endif
    }

    deinit {
        #if canImport(SQLite3)
        if let db {
            sqlite3_close(db)
        }
        #endif
    }

    public func metadata() -> SQLiteLexiconMetadata? {
        #if canImport(SQLite3)
        lock.lock()
        defer { lock.unlock() }
        guard let db else { return nil }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT key, value FROM meta;", -1, &stmt, nil) == SQLITE_OK,
              let stmt else { return nil }
        defer { sqlite3_finalize(stmt) }
        var kv: [String: String] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let k = Self.stringColumn(stmt, 0), let v = Self.stringColumn(stmt, 1) {
                kv[k] = v
            }
        }
        guard let countStr = kv["entryCount"], let count = Int(countStr) else { return nil }
        return SQLiteLexiconMetadata(
            entryCount: count,
            stressCoveragePct: Double(kv["stressCoveragePct"] ?? "") ?? 0,
            formCoveragePct: Double(kv["formCoveragePct"] ?? "") ?? 0,
            license: kv["license"] ?? "",
            attribution: kv["attribution"] ?? "",
            updatedAt: kv["updatedAt"] ?? ""
        )
        #else
        return nil
        #endif
    }

    /// Searches exact lemma, exact inflected form, prefix lemma, and Chinese gloss matches.
    /// Ranks Chinese-glossed entries (including inflected-form base lemmas like `политический` for `политическая`)
    /// ahead of rare Russian-only `俄解：` stubs, and populates real SQLite `forms` when indexed.
    public func search(_ rawQuery: String, limit: Int = 20) -> [Lexeme] {
        #if canImport(SQLite3)
        let trimmed = RussianTextProcessor.stripAcuteAccents(from: rawQuery)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard !trimmed.isEmpty else { return [] }
        let maxResults = max(1, limit)
        let isRussian = trimmed.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) }

        lock.lock()
        defer { lock.unlock() }
        guard let db else { return [] }

        var ranked: [(tier: Int, order: Int, lexeme: Lexeme)] = []
        var seenIDs = Set<String>()
        var seq = 0

        func addCandidates(_ rows: [Lexeme], zhTier: Int, ruStubTier: Int) {
            for row in rows {
                guard seenIDs.insert(row.id).inserted else { continue }
                let isRuStub = Self.isRussianOnlyStub(row.gloss)
                ranked.append((isRuStub ? ruStubTier : zhTier, seq, row))
                seq += 1
            }
        }

        if isRussian {
            let key = RussianTextProcessor.normalizedSearchKey(for: trimmed)

            // 1. Exact lemma matches (Chinese-glossed = Tier 0, Russian-only stub = Tier 2)
            let exactLemmas = queryEntries(db: db, sql: """
                SELECT id, lemma, stress, gloss, examples_json
                FROM entries WHERE norm_lemma = ? LIMIT ?;
                """, bind: key, limit: maxResults)
            addCandidates(exactLemmas, zhTier: 0, ruStubTier: 2)

            // 2. Always check inflected-form matches too so e.g. `политическая` surfaces
            // Chinese-glossed `политический` (Tier 1) ahead of rare Russian-only stub (Tier 2)!
            let formMatches = queryEntries(db: db, sql: """
                SELECT DISTINCT e.id, e.lemma, e.stress, e.gloss, e.examples_json
                FROM forms f JOIN entries e ON e.id = f.entry_id
                WHERE f.norm_form = ? LIMIT ?;
                """, bind: key, limit: maxResults)
            addCandidates(formMatches, zhTier: 1, ruStubTier: 3)

            // 3. Prefix lemma matches if more results are needed
            if ranked.count < maxResults {
                let prefixMatches = queryEntries(db: db, sql: """
                    SELECT id, lemma, stress, gloss, examples_json
                    FROM entries WHERE norm_lemma LIKE ? LIMIT ?;
                    """, bind: "\(key)%", limit: maxResults)
                addCandidates(prefixMatches, zhTier: 4, ruStubTier: 5)
            }
        } else {
            let zhPattern = "%\(trimmed.lowercased())%"
            let zhMatches = queryEntries(db: db, sql: """
                SELECT id, lemma, stress, gloss, examples_json
                FROM entries WHERE norm_gloss LIKE ? LIMIT ?;
                """, bind: zhPattern, limit: maxResults)
            addCandidates(zhMatches, zhTier: 0, ruStubTier: 1)
        }

        ranked.sort {
            if $0.tier != $1.tier { return $0.tier < $1.tier }
            return $0.order < $1.order
        }

        let top = Array(ranked.prefix(maxResults).map(\.lexeme))
        guard hasEntryIdFormIndex else { return top }

        // Hydrate real Wiktionary/UniMorph inflected forms for top results (fast indexed lookup)
        return top.enumerated().map { idx, item in
            guard idx < 6 else { return item }
            let forms = fetchFormsLocked(db: db, entryID: item.id, limit: 48)
            guard !forms.isEmpty else { return item }
            return Lexeme(
                id: item.id,
                lemma: item.lemma,
                stress: item.stress,
                gloss: item.gloss,
                forms: forms,
                examples: item.examples,
                source: item.source
            )
        }
        #else
        return []
        #endif
    }

    public static func isRussianOnlyStub(_ gloss: String) -> Bool {
        let trimmed = gloss.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("俄解：") || trimmed.hasPrefix("俄解:") {
            return true
        }
        // Check if gloss lacks any CJK ideographs
        let hasCJK = trimmed.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        return !hasCJK
    }

    #if canImport(SQLite3)
    private static func detectFormsEntryIdIndex(db: OpaquePointer) -> Bool {
        var stmt: OpaquePointer?
        let sql = "SELECT 1 FROM sqlite_master WHERE type='index' AND name='idx_forms_entry_id' LIMIT 1;"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return false }
        defer { sqlite3_finalize(stmt) }
        return sqlite3_step(stmt) == SQLITE_ROW
    }

    private func fetchFormsLocked(db: OpaquePointer, entryID: String, limit: Int) -> [WordForm] {
        var stmt: OpaquePointer?
        let sql = "SELECT surface, label FROM forms WHERE entry_id = ? LIMIT ?;"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, entryID, -1, transient)
        sqlite3_bind_int(stmt, 2, Int32(limit))

        var out: [WordForm] = []
        var seen = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let surface = Self.stringColumn(stmt, 0),
                  let label = Self.stringColumn(stmt, 1),
                  !surface.isEmpty else { continue }
            let dedupKey = "\(label)|\(surface)"
            if seen.insert(dedupKey).inserted {
                out.append(WordForm(surface: surface, label: label))
            }
        }
        return out
    }

    private func queryEntries(db: OpaquePointer, sql: String, bind: String, limit: Int) -> [Lexeme] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, bind, -1, transient)
        sqlite3_bind_int(stmt, 2, Int32(limit))

        var out: [Lexeme] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = Self.stringColumn(stmt, 0),
                  let lemma = Self.stringColumn(stmt, 1),
                  let gloss = Self.stringColumn(stmt, 3) else { continue }
            let stress = Self.stringColumn(stmt, 2)
            let examples: [String]?
            if let exJSON = Self.stringColumn(stmt, 4),
               let data = exJSON.data(using: .utf8),
               let parsed = try? JSONDecoder().decode([String].self, from: data) {
                examples = parsed
            } else {
                examples = nil
            }
            out.append(Lexeme(id: id, lemma: lemma, stress: stress, gloss: gloss, forms: nil, examples: examples, source: nil))
        }
        return out
    }

    private static func stringColumn(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard let cStr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: cStr)
    }
    #endif
}
