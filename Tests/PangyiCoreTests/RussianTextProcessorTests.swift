import XCTest
@testable import PangyiCore

final class RussianTextProcessorTests: XCTestCase {

    func testCoreScenarioSentenceTokenization() throws {
        let sentence = "Мне нужно записаться к врачу."
        let tokens = RussianTextProcessor.tokenize(sentence)
        let russianWords = tokens.filter { $0.kind == .russianWord }

        XCTAssertEqual(
            russianWords.map(\.normalized),
            ["мне", "нужно", "записаться", "к", "врачу"]
        )
        XCTAssertEqual(tokens.map(\.surface).joined(), sentence)

        let vrachu = try XCTUnwrap(russianWords.last)
        let swiftRange = try XCTUnwrap(Range(vrachu.utf16Range, in: sentence))
        XCTAssertEqual(String(sentence[swiftRange]), "врачу")
    }

    func testHyphenatedRussianWordsAndDashes() {
        let text = "Кто-то говорит по-русски — очень хорошо!"
        let words = RussianTextProcessor.extractRussianWords(from: text)

        XCTAssertEqual(
            words.map(\.normalized),
            ["кто-то", "говорит", "по-русски", "очень", "хорошо"]
        )
    }

    func testAcuteAccentStrippingAndYoFolding() {
        let accented = "врачу\u{0301} всё ещё зде́сь"
        let words = RussianTextProcessor.extractRussianWords(from: accented)

        XCTAssertEqual(words.count, 4)
        XCTAssertTrue(words[0].hasAcuteAccent)
        XCTAssertEqual(words[0].normalized, "врачу")
        XCTAssertEqual(words[1].normalized, "всё")
        XCTAssertEqual(words[1].foldYoKey, "все")
        XCTAssertEqual(words[2].normalized, "ещё")
        XCTAssertEqual(words[2].foldYoKey, "еще")
        XCTAssertTrue(words[3].hasAcuteAccent)
        XCTAssertEqual(words[3].normalized, "здесь")
    }

    func testApplyAcuteAccentValidation() {
        XCTAssertEqual(
            RussianTextProcessor.applyAcuteAccent(to: "врачу", atVowelCharacterIndex: 4),
            "врачу\u{0301}"
        )
        XCTAssertNil(RussianTextProcessor.applyAcuteAccent(to: "врачу", atVowelCharacterIndex: 0))
        XCTAssertNil(RussianTextProcessor.applyAcuteAccent(to: "врачу", atVowelCharacterIndex: 10))
    }

    func testChineseRussianMixedInput() {
        let mixed = "老师说：\"Стали известны результаты экзамена 2026\"，请问стали这里怎么翻译？"
        let tokens = RussianTextProcessor.tokenize(mixed)
        let russianWords = tokens.filter { $0.kind == .russianWord }

        XCTAssertEqual(
            russianWords.map(\.normalized),
            ["стали", "известны", "результаты", "экзамена", "стали"]
        )
        XCTAssertEqual(tokens.map(\.surface).joined(), mixed)
    }

    func testNonRussianCyrillicExcludedFromRussianWords() {
        let text = "Москва и Київ — разные города."
        let tokens = RussianTextProcessor.tokenize(text)
        let russianWords = tokens.filter { $0.kind == .russianWord }

        // "Київ" 含非俄语字母 ї，不应被识别为可查词的俄语词，也不应被拆成碎片
        XCTAssertEqual(russianWords.map(\.normalized), ["москва", "и", "разные", "города"])
        XCTAssertTrue(tokens.contains { $0.surface == "Київ" && $0.kind == .otherWord })
        XCTAssertEqual(tokens.map(\.surface).joined(), text)
    }

    func testStableIDHashIsDeterministicAndDistinguishesInputs() {
        let h1 = RussianTextProcessor.stableIDHash(for: "Москва и ёлка")
        let h2 = RussianTextProcessor.stableIDHash(for: "Москва и ёлка")
        let h3 = RussianTextProcessor.stableIDHash(for: "Москва и елка")
        XCTAssertEqual(h1, h2)
        XCTAssertEqual(h1.count, 16)
        XCTAssertNotEqual(h1, h3)
    }

    func testNormalizedSearchKeyHandlesStressYoCaseAndWhitespace() {
        XCTAssertEqual(
            RussianTextProcessor.normalizedSearchKey(for: "  Ёлка\tи   мо\u{0301}ре\n "),
            "елка и море"
        )
        XCTAssertEqual(
            RussianTextProcessor.normalizedSearchKey(for: "МОСКВА́"),
            RussianTextProcessor.normalizedSearchKey(for: "москва")
        )
        XCTAssertEqual(RussianTextProcessor.normalizedSearchKey(for: "   \n\t  "), "")
    }
}
