import XCTest
#if canImport(SQLite3)
import SQLite3
#endif
@testable import PangyiCore

final class SQLiteLexiconStoreTests: XCTestCase {
    func testMissingDatabaseReturnsNilGracefully() {
        let missing = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("pangyi-nonexistent-\(UUID().uuidString).sqlite")
        XCTAssertNil(SQLiteLexiconStore(databaseURL: missing))
    }

    func testOpensAndQueriesSQLiteDatabaseWhenAvailable() {
        #if canImport(SQLite3)
        // Only validates in-process SQLite3 linkage and empty-query safety without bundling a large fixture.
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("pangyi-test-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }

        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        let setupSQL = """
        CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE entries (
            id TEXT PRIMARY KEY,
            lemma TEXT NOT NULL,
            norm_lemma TEXT NOT NULL,
            stress TEXT,
            pos TEXT,
            gloss TEXT NOT NULL,
            norm_gloss TEXT NOT NULL,
            examples_json TEXT,
            source TEXT NOT NULL
        );
        CREATE TABLE forms (
            norm_form TEXT NOT NULL,
            entry_id TEXT NOT NULL,
            surface TEXT NOT NULL,
            label TEXT NOT NULL
        );
        INSERT INTO meta VALUES ('entryCount','1'),('stressCoveragePct','100.0'),('formCoveragePct','100.0'),('license','CC BY-SA 4.0'),('attribution','Test'),('updatedAt','2026-12-18');
        INSERT INTO entries VALUES ('e1','столица','столица','столи́ца','名词','名词 · 首都','名词 · 首都','[\"Москва́ — столи́ца Росси́и.\\n莫斯科是俄罗斯的首都。\"]','test');
        INSERT INTO forms VALUES ('столицы','e1','столицы','N;INAN;FEM;SG;GEN');
        """
        XCTAssertEqual(sqlite3_exec(db, setupSQL, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)

        guard let store = SQLiteLexiconStore(databaseURL: url) else {
            return XCTFail("Expected SQLiteLexiconStore to open valid database")
        }
        let meta = store.metadata()
        XCTAssertEqual(meta?.entryCount, 1)
        XCTAssertEqual(meta?.stressCoveragePct, 100.0)

        XCTAssertTrue(store.search("").isEmpty)
        XCTAssertEqual(store.search("столица").first?.stress, "столи́ца")
        XCTAssertEqual(store.search("столицы").first?.lemma, "столица")
        XCTAssertEqual(store.search("首都").first?.lemma, "столица")
        XCTAssertEqual(store.search("столица").first?.examples?.count, 1)
        #endif
    }
}
