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

    func testLexiconPackStoreInstallsAndLoadsSQLitePackWithSHA256Verification() throws {
        #if canImport(SQLite3)
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pangyi-sqlite-pack-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let srcDB = tmpDir.appendingPathComponent("source.sqlite")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(srcDB.path, &db), SQLITE_OK)
        let sql = """
        CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE entries (
            id TEXT PRIMARY KEY, lemma TEXT NOT NULL, norm_lemma TEXT NOT NULL,
            stress TEXT, pos TEXT, gloss TEXT NOT NULL, norm_gloss TEXT NOT NULL,
            examples_json TEXT, source TEXT NOT NULL
        );
        CREATE TABLE forms (norm_form TEXT NOT NULL, entry_id TEXT NOT NULL, surface TEXT NOT NULL, label TEXT NOT NULL);
        INSERT INTO meta VALUES ('entryCount','1'),('stressCoveragePct','100.0'),('formCoveragePct','0.0'),('license','CC BY-SA 4.0'),('attribution','Wiktionary'),('updatedAt','2026-12-18');
        INSERT INTO entries VALUES ('sq-1','космонавтика','космонавтика','космона́втика','名词','名词 · 航天学','名词 · 航天学',NULL,'test');
        """
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)

        let rawData = try Data(contentsOf: srcDB)
        let sha = LexiconPackStore.sha256Hex(of: rawData) ?? String(repeating: "a", count: 64)
        let entry = LexiconPackEntry(
            id: "ru-sqlite-ext",
            titleZh: "俄语 SQLite 扩展库",
            titleRu: "SQLite словарь",
            version: 2,
            license: "CC BY-SA 4.0",
            licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
            attribution: "Wiktionary (CC BY-SA 4.0)",
            downloadURL: "https://github.com/russianhub/pangyi-ios/releases/download/lexicon-v2/ru-sqlite-ext.sqlite",
            byteSize: Int64(rawData.count),
            sha256: sha,
            entryCount: 1
        )
        let packDir = tmpDir.appendingPathComponent("installed", isDirectory: true)
        let packStore = LexiconPackStore(directoryURL: packDir)
        let installed = try packStore.install(data: rawData, manifestEntry: entry)
        XCTAssertEqual(installed.entryCount, 1)
        XCTAssertEqual(packStore.loadAllInstalledPacks().count, 1)

        let stores = packStore.loadAllInstalledSQLiteStores()
        XCTAssertEqual(stores.count, 1)
        let index = OfflineLexiconIndex(sqliteStores: stores)
        XCTAssertEqual(index.search("космонавтика").first?.stress, "космона́втика")
        XCTAssertEqual(index.search("航天学").first?.lemma, "космонавтика")

        packStore.removePack(id: "ru-sqlite-ext")
        XCTAssertTrue(packStore.loadAllInstalledSQLiteStores().isEmpty)
        #endif
    }
}
