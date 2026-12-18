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
/// minimal RAM overhead and instant cold start.
public final class SQLiteLexiconStore: @unchecked Sendable {
    private let lock = NSLock()
    #if canImport(SQLite3)
    private var db: OpaquePointer?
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

        var results: [Lexeme] = []
        var seenIDs = Set<String>()

        func appendRows(_ rows: [Lexeme]) {
            for row in rows where results.count < maxResults {
                if seenIDs.insert(row.id).inserted {
                    results.append(row)
                }
            }
        }

        if isRussian {
            let key = RussianTextProcessor.normalizedSearchKey(for: trimmed)
            appendRows(queryEntries(db: db, sql: """
                SELECT id, lemma, stress, gloss, examples_json
                FROM entries WHERE norm_lemma = ? LIMIT ?;
                """, bind: key, limit: maxResults))

            if results.count < maxResults {
                appendRows(queryEntries(db: db, sql: """
                    SELECT DISTINCT e.id, e.lemma, e.stress, e.gloss, e.examples_json
                    FROM forms f JOIN entries e ON e.id = f.entry_id
                    WHERE f.norm_form = ? LIMIT ?;
                    """, bind: key, limit: maxResults - results.count))
            }

            if results.count < maxResults {
                appendRows(queryEntries(db: db, sql: """
                    SELECT id, lemma, stress, gloss, examples_json
                    FROM entries WHERE norm_lemma LIKE ? LIMIT ?;
                    """, bind: "\(key)%", limit: maxResults - results.count))
            }
        } else {
            let zhPattern = "%\(trimmed.lowercased())%"
            appendRows(queryEntries(db: db, sql: """
                SELECT id, lemma, stress, gloss, examples_json
                FROM entries WHERE norm_gloss LIKE ? LIMIT ?;
                """, bind: zhPattern, limit: maxResults))
        }

        return results
        #else
        return []
        #endif
    }

    #if canImport(SQLite3)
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
