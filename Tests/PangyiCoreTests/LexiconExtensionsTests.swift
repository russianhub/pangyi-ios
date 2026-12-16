import XCTest
@testable import PangyiCore

final class LexiconExtensionsTests: XCTestCase {
    func testHomographFavoritesKeepDistinctIDs() {
        let s1 = HomographSense(id: "zamok-castle", stressed: "за\u{0301}мок", meaningZh: "城堡", meaningRu: "крепость", exampleRu: "За\u{0301}мок.", exampleZh: "城堡。")
        let s2 = HomographSense(id: "zamok-lock", stressed: "замо\u{0301}к", meaningZh: "锁", meaningRu: "замок", exampleRu: "Замо\u{0301}к.", exampleZh: "锁。")
        let repo = StudyRepository(persistence: InMemoryStudyPersistence())
        repo.upsertFavorite(s1.makeFavoriteStudyItem(baseWord: "замок"))
        repo.upsertFavorite(s2.makeFavoriteStudyItem(baseWord: "замок"))
        XCTAssertEqual(repo.allItems().count, 2)
    }

    func testAccentAnnotatorFlagsAmbiguousZamokAndMarksKnownWords() {
        let ds = LexiconExtensionDataset(
            version: 1,
            language: "ru",
            rootFamilies: [],
            homographs: [
                HomographGroup(id: "homo-zamok", baseWord: "замок", senses: [
                    HomographSense(id: "zamok-castle", stressed: "за\u{0301}мок", meaningZh: "城堡", meaningRu: "крепость", exampleRu: "", exampleZh: "")
                ])
            ],
            accentDictionary: ["привет": "приве\u{0301}т"]
        )
        let res = AccentAnnotator.annotate(text: "Привет, замок!", dataset: ds, selectedSenses: ["homo-zamok": "zamok-castle"])
        XCTAssertEqual(res.annotatedText, "Приве\u{0301}т, за\u{0301}мок!")
        XCTAssertEqual(res.ambiguousWords.map(\.baseWord), ["замок"])
    }

    func testExpandedLexiconDatasetHasSixteenRootsFourteenHomographsAndTwoZamokSenses() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/lexicon-extensions.json"))
        let ds = try LexiconExtensionDataset.decode(from: data)
        XCTAssertGreaterThanOrEqual(ds.rootFamilies.count, 16)
        XCTAssertGreaterThanOrEqual(ds.homographs.count, 14)
        let zamok = ds.homographs.first(where: { $0.baseWord == "замок" })
        XCTAssertEqual(zamok?.senses.count, 2)
    }

    func testWordRootQuizBuilderGeneratesSixQuestionsWithValidAnswerIndex() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/lexicon-extensions.json"))
        let ds = try LexiconExtensionDataset.decode(from: data)

        let questions = WordRootQuizBuilder.buildQuestions(from: ds.rootFamilies, limit: 6)
        XCTAssertEqual(questions.count, 6)
        for q in questions {
            XCTAssertGreaterThanOrEqual(q.options.count, 2)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
            XCTAssertFalse(q.root.isEmpty)
        }
    }

func testContextDisambiguationStoreAndZamokSeparateFavoriteIDs() throws {
        let suiteName = "pangyi.test.context.disambig.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/lexicon-extensions.json"))
        let ds = try LexiconExtensionDataset.decode(from: data)

        guard let zamok = ds.homographs.first(where: { $0.baseWord.lowercased() == "замок" }) else {
            XCTFail("Expected замок homograph group")
            return
        }
        XCTAssertGreaterThanOrEqual(zamok.senses.count, 2)
        let fav1 = zamok.senses[0].makeFavoriteStudyItem(baseWord: zamok.baseWord)
        let fav2 = zamok.senses[1].makeFavoriteStudyItem(baseWord: zamok.baseWord)
        XCTAssertNotEqual(fav1.id, fav2.id)

        ContextDisambiguationStore.save(groupID: zamok.id, senseID: zamok.senses[1].id, defaults: defaults)
        XCTAssertEqual(ContextDisambiguationStore.selectedSenseID(for: zamok.id, defaults: defaults), zamok.senses[1].id)
    }

func testStressMinimalPairQuizIncludesBothZamokSenses() throws {
        let suiteName = "pangyi.test.lexicon.stresspair.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("backend/data/lexicon-extensions.json"))
        let ds = try LexiconExtensionDataset.decode(from: data)

        let questions = StressMinimalPairQuizBuilder.buildQuestions(from: ds.homographs, limit: 6)
        XCTAssertEqual(questions.count, 6)
        let zamokQs = questions.filter { $0.baseWord.lowercased() == "замок" }
        XCTAssertEqual(zamokQs.count, 2)
        XCTAssertNotEqual(zamokQs[0].senseID, zamokQs[1].senseID)
        for q in questions {
            XCTAssertGreaterThanOrEqual(q.options.count, 2)
            XCTAssertTrue(q.options.indices.contains(q.correctIndex))
        }
        _ = StressMinimalPairWrongStore.recordWrong(questionID: questions[0].id, defaults: defaults)
        XCTAssertEqual(StressMinimalPairWrongStore.load(defaults: defaults), [questions[0].id])
    }
}
