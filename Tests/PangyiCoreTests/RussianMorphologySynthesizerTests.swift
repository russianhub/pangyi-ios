import Foundation
import Testing
@testable import PangyiCore
#if canImport(SQLite3)
import SQLite3
#endif

@Suite("RussianMorphologySynthesizer & Chinese-First Lexicon Ranking Tests")
struct RussianMorphologySynthesizerTests {

    @Test("Adjective политический synthesizes full 6-case declension, 4 forms, and 7-letter rule usage")
    func synthesizesAdjectivePoliticheskiy() throws {
        let entry = Lexeme(id: "adj1", lemma: "политический", stress: "полити́ческий", gloss: "形容词：政治的；政治上的", forms: nil, examples: nil, source: nil)
        let guide = try #require(RussianMorphologySynthesizer.synthesize(for: entry))
        let grammar = try #require(guide.grammar)
        #expect(grammar.nounCases?.count == 6)
        #expect(grammar.adjectiveForms?.count == 4)
        #expect(grammar.adjectiveForms?.contains { $0.surface == "политическая" } == true)
        #expect(grammar.adjectiveForms?.contains { $0.surface == "политические" } == true)
        #expect(grammar.usageRule?.contains("七字母") == true)
        #expect(!guide.usagePoints.isEmpty)
    }

    @Test("Feminine inflected stub политическая suggests base lemma политический and still provides full declension")
    func inflectedStubSuggestsBaseLemma() throws {
        let entry = Lexeme(id: "stub1", lemma: "политическая", stress: "полити́ческая", gloss: "俄解：разг. женщина — политическая заключённая", forms: nil, examples: nil, source: nil)
        let guide = try #require(RussianMorphologySynthesizer.synthesize(for: entry))
        #expect(guide.suggestedBaseLemma == "политический")
        #expect(guide.grammar?.nounCases?.count == 6)
    }

    @Test("Nouns and verbs synthesize full 6-case declensions and 6-person conjugations")
    func synthesizesNounsAndVerbs() throws {
        let noun = Lexeme(id: "n1", lemma: "история", stress: "исто́рия", gloss: "名词：历史；故事", forms: nil, examples: nil, source: nil)
        let nounGuide = try #require(RussianMorphologySynthesizer.synthesize(for: noun))
        #expect(nounGuide.grammar?.gender == "阴性")
        #expect(nounGuide.grammar?.nounCases?.count == 6)
        #expect(nounGuide.grammar?.nounCases?.last?.singular == "истории")

        let verb = Lexeme(id: "v1", lemma: "говорить", stress: "говори́ть", gloss: "动词：说；讲", forms: nil, examples: nil, source: nil)
        let verbGuide = try #require(RussianMorphologySynthesizer.synthesize(for: verb))
        #expect(verbGuide.grammar?.verbConjugation?.count == 6)
        #expect(verbGuide.grammar?.pastForms?.contains("говорил") == true)
        #expect(verbGuide.grammar?.imperative != nil)
    }

    @Test("Real UniMorph forms are organized into structured tables and localized to Chinese")
    func parsesRealUniMorphForms() throws {
        let forms = [
            WordForm(surface: "столица", label: "N;INAN;FEM;SG;NOM"),
            WordForm(surface: "столицы", label: "N;INAN;FEM;SG;GEN"),
            WordForm(surface: "столице", label: "N;INAN;FEM;SG;DAT"),
            WordForm(surface: "столицы", label: "N;INAN;FEM;PL;NOM"),
            WordForm(surface: "столиц", label: "N;INAN;FEM;PL;GEN")
        ]
        let entry = Lexeme(id: "u1", lemma: "столица", stress: "столи́ца", gloss: "名词：首都", forms: forms, examples: nil, source: nil)
        let guide = try #require(RussianMorphologySynthesizer.synthesize(for: entry))
        #expect(guide.grammar?.summaryTag.contains("词库实测") == true)
        #expect(guide.grammar?.nounCases?.first(where: { $0.caseName.contains("二格") })?.plural == "столиц")
        #expect(RussianMorphologySynthesizer.localizeFormLabel("N;INAN;FEM;SG;GEN") == "阴性 · 单数 · 二格（属格）")
    }

    #if canImport(SQLite3)
    @Test("SQLiteLexiconStore ranks Chinese-glossed inflected match политический above Russian-only stub политическая and hydrates forms")
    func sqliteRanksChineseLemmaAboveRussianStubAndHydratesForms() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pangyi-rank-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let dbURL = dir.appendingPathComponent("rank.sqlite")
        var db: OpaquePointer?
        #expect(sqlite3_open(dbURL.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }

        let sql = """
        CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        INSERT INTO meta VALUES ('entryCount', '2');
        CREATE TABLE entries (id TEXT PRIMARY KEY, lemma TEXT NOT NULL, norm_lemma TEXT NOT NULL, stress TEXT, pos TEXT, gloss TEXT NOT NULL, norm_gloss TEXT NOT NULL, examples_json TEXT, source TEXT NOT NULL);
        CREATE TABLE forms (norm_form TEXT NOT NULL, entry_id TEXT NOT NULL, surface TEXT NOT NULL, label TEXT NOT NULL);
        INSERT INTO entries VALUES ('e_stub', 'политическая', 'политическая', 'полити́ческая', 'noun', '俄解：разг. женщина — политическая заключённая', '俄解', NULL, 'ru');
        INSERT INTO entries VALUES ('e_main', 'политический', 'политический', 'полити́ческий', 'adj', '形容词：政治的；政治上的', '政治的', NULL, 'zh');
        INSERT INTO forms VALUES ('политическая', 'e_main', 'политическая', 'ADJ;FEM;SG;NOM');
        INSERT INTO forms VALUES ('политическое', 'e_main', 'политическое', 'ADJ;NEUT;SG;NOM');
        INSERT INTO forms VALUES ('политические', 'e_main', 'политические', 'ADJ;PL;NOM');
        CREATE INDEX idx_entries_norm_lemma ON entries(norm_lemma);
        CREATE INDEX idx_forms_norm_form ON forms(norm_form);
        CREATE INDEX idx_forms_entry_id ON forms(entry_id);
        """
        #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)

        let store = try #require(SQLiteLexiconStore(databaseURL: dbURL))
        let results = store.search("политическая", limit: 10)
        #expect(results.count == 2)
        // Main Chinese-glossed adjective MUST rank #1 above Russian-only stub!
        #expect(results[0].lemma == "политический")
        #expect(results[0].forms?.count == 3)
        #expect(results[1].lemma == "политическая")
    }
    #endif
}
