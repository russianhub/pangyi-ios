import XCTest
@testable import PangyiCore

final class OfflineLexiconIndexTests: XCTestCase {
    private func loadOfflineFile(_ relativePath: String) -> Data? {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let candidate = dir.appendingPathComponent(relativePath)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return try? Data(contentsOf: candidate)
            }
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        return nil
    }

    private func makeIndex() -> OfflineLexiconIndex {
        OfflineLexiconIndex.fromBundle(
            wordBooksData: loadOfflineFile("App/OfflineData/wordbooks.json"),
            lexiconData: loadOfflineFile("App/OfflineData/lexicon.json")
        )
    }

    func testChineseBasicQueriesAllMatch() {
        let index = makeIndex()
        let chineseWords = [
            "你好", "谢谢", "再见", "学习", "大学", "学生", "老师", "朋友",
            "俄罗斯", "中国", "吃饭", "喜欢", "工作", "篮球", "超市", "医院"
        ]
        for query in chineseWords {
            let hits = index.search(query)
            XCTAssertFalse(hits.isEmpty, "Expected offline match for Chinese query: \(query)")
        }
        let helloHits = index.search("你好")
        XCTAssertTrue(helloHits.contains { $0.lemma == "привет" || $0.lemma == "здравствуйте" })
    }

    func testRussianBasicQueriesAllMatch() {
        let index = makeIndex()
        let russianWords = [
            "привет", "здравствуйте", "спасибо", "пока", "учиться",
            "университет", "студент", "друг", "работа", "любить",
            "баскетбол", "магазин"
        ]
        for query in russianWords {
            let hits = index.search(query)
            XCTAssertFalse(hits.isEmpty, "Expected offline match for Russian query: \(query)")
        }
    }

    func testRussianInflectedFormsAllMatch() {
        let index = makeIndex()
        let expected: [(form: String, lemma: String)] = [
            ("студента", "студент"),
            ("студенты", "студент"),
            ("друзья", "друг"),
            ("иду", "идти"),
            ("шёл", "идти"),
            ("шел", "идти"), // е/ё compatibility
            ("говорю", "говорить"),
            ("говорил", "говорить"),
            ("книги", "книга"),
            ("учусь", "учиться"),
            ("людей", "человек")
        ]
        for pair in expected {
            let hits = index.search(pair.form)
            XCTAssertTrue(
                hits.contains { RussianTextProcessor.normalizedSearchKey(for: $0.lemma) == RussianTextProcessor.normalizedSearchKey(for: pair.lemma) },
                "Expected inflected form '\(pair.form)' to match lemma '\(pair.lemma)', got: \(hits.map(\.lemma))"
            )
        }
    }

    func testStressAndCaseInsensitiveSearchAndEmptyInput() {
        let index = makeIndex()
        XCTAssertTrue(index.search("").isEmpty)
        XCTAssertTrue(index.search("   ").isEmpty)
        XCTAssertFalse(index.search("ПРИВЕ́Т").isEmpty)
        XCTAssertFalse(index.search("спаси́бо").isEmpty)
    }

    func testMergeAndDeduplicatePreservesLocalAndRemote() {
        let local = [Lexeme(id: "l1", lemma: "привет", stress: "приве́т", gloss: "感叹词 · 你好")]
        let remote = [
            Lexeme(id: "r1", lemma: "привет", stress: "приве́т", gloss: "感叹词 · 你好"),
            Lexeme(id: "r2", lemma: "приветствие", stress: "приве́тствие", gloss: "名词 · 问候")
        ]
        let merged = OfflineLexiconIndex.mergeAndDeduplicate(local: local, remote: remote, query: "привет")
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged.first?.lemma, "привет")
    }
}
