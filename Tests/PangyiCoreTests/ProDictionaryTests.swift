import XCTest
@testable import PangyiCore

final class ProDictionaryTests: XCTestCase {
    private func makeIndex() -> OfflineLexiconIndex {
        OfflineLexiconIndex()
    }

    func testAll24RegressionWordsPresentAndProfiled() {
        let index = makeIndex()
        let requiredWords = [
            "привет", "здравствуйте", "замок", "учиться", "изучать",
            "идти", "ходить", "ехать", "ездить", "говорить", "сказать",
            "человек", "люди", "друг", "друзья", "книга",
            "хороший", "красивый", "можно", "нужно",
            "в", "на", "из", "с"
        ]
        for word in requiredWords {
            let hits = index.search(word)
            XCTAssertFalse(hits.isEmpty, "Expected offline match for V3.0 regression word: \(word)")
            let profile = hits.compactMap { ProDictionaryCatalog.profile(for: $0) }.first
            XCTAssertNotNil(profile, "Expected ProLexemeProfile for V3.0 regression word: \(word)")
        }
    }

    func testHomographZamokSeparatesCastleAndLock() {
        let index = makeIndex()
        let hits = index.search("замок")
        let stresses = Set(hits.compactMap(\.stress))
        XCTAssertTrue(stresses.contains("за́мок"), "Expected castle stress за́мок")
        XCTAssertTrue(stresses.contains("замо́к"), "Expected lock stress замо́к")
    }

    func testPrivetSeparatesSensesAndClassifiesPrivetikAsDerived() {
        let index = makeIndex()
        let hits = index.search("привет")
        guard let privet = hits.first(where: { $0.lemma == "привет" }),
              let profile = ProDictionaryCatalog.profile(for: privet) else {
            return XCTFail("Missing pro profile for привет")
        }
        XCTAssertGreaterThanOrEqual(profile.senses.count, 2, "привет must cover interjection and noun senses")
        XCTAssertFalse(
            (privet.forms ?? []).contains(where: { $0.surface.contains("приве́тик") || $0.surface.contains("приветик") }),
            "приветик must NOT be mislabeled as a grammatical inflection of привет"
        )
        XCTAssertTrue(
            profile.relations.contains(where: { $0.word == "приветик" && $0.type == .derived }),
            "приветик must be explicitly classified as .derived"
        )
    }

    func testIrregularPluralsAndMotionAndAspectPairs() {
        let index = makeIndex()
        XCTAssertTrue(index.search("люди").contains { $0.lemma == "человек" })
        XCTAssertTrue(index.search("друзья").contains { $0.lemma == "друг" })
        XCTAssertTrue(index.search("шёл").contains { $0.lemma == "идти" })
        XCTAssertTrue(index.search("шел").contains { $0.lemma == "идти" })

        if let idti = ProDictionaryCatalog.allProfiles.first(where: { $0.lemma == "идти" }) {
            XCTAssertTrue(idti.comparisons.contains { $0.targetWord == "ходить" })
        }
        if let gov = ProDictionaryCatalog.allProfiles.first(where: { $0.lemma == "говорить" }) {
            XCTAssertEqual(gov.grammar?.aspectPair, "сказа́ть")
        }
    }

    func testLocalSearchP95Under100ms() {
        let index = makeIndex()
        let queries = ["привет", "замок", "你好", "谢谢", "студента", "идти", "大学", "друзья", "книга", "в"]
        var durationsMs: [Double] = []
        for _ in 0..<5 {
            for q in queries {
                let start = Date()
                _ = index.search(q)
                durationsMs.append(Date().timeIntervalSince(start) * 1000.0)
            }
        }
        durationsMs.sort()
        let p95 = durationsMs[Int(Double(durationsMs.count) * 0.95) - 1]
        XCTAssertLessThan(p95, 100.0, "Local search P95 should be < 100ms, got \(p95)ms")
    }
}
