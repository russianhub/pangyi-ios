import Foundation
import XCTest
@testable import PangyiCore

final class ListeningCourseTests: XCTestCase {
    private func repoRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testDecodeRealListeningCourseHasSixDialoguesWithSixPlusLines() throws {
        let url = repoRootURL()
            .appendingPathComponent("backend")
            .appendingPathComponent("data")
            .appendingPathComponent("listening-course.json")
        let data = try Data(contentsOf: url)
        let course = try ListeningCourse.decode(from: data)
        XCTAssertEqual(course.version, 1)
        XCTAssertEqual(course.language, "ru")
        XCTAssertEqual(course.dialogues.count, 6)
        XCTAssertTrue(course.dialogues.allSatisfy { $0.lines.count >= 6 })
    }

    func testDictationEvaluatorHandlesAccentsPunctuationAndStrictVsLenientYo() {
        let strictPass = WordLevelDictationEvaluator.evaluate(
            expected: "Всё будет готово!",
            actual: "  всё   будет готово  ",
            yoPolicy: .strict
        )
        XCTAssertTrue(strictPass.isCorrect)

        let strictFail = WordLevelDictationEvaluator.evaluate(
            expected: "зелёный",
            actual: "зеленый",
            yoPolicy: .strict
        )
        XCTAssertFalse(strictFail.isCorrect)
        XCTAssertTrue(strictFail.diff.contains { $0.kind == .missing || $0.kind == .extra })

        let lenientPass = WordLevelDictationEvaluator.evaluate(
            expected: "зелёный",
            actual: "зеле\u{0301}ный",
            yoPolicy: .lenient
        )
        XCTAssertTrue(lenientPass.isCorrect)
    }

    func testMixedSpeechSegmenterPreservesOrderDigitsAndPunctuation() {
        let segments = MixedSpeechSegmenter.segment("今天学 2 个词：за́мок 和 замо́к！")
        XCTAssertEqual(segments.count, 4)
        XCTAssertEqual(segments[0].language, .chinese)
        XCTAssertTrue(segments[0].text.contains("2"))
        XCTAssertEqual(segments[1].language, .russian)
        XCTAssertEqual(segments[2].language, .chinese)
        XCTAssertEqual(segments[3].language, .russian)
    }

    func testWordPlaylistQueueLoopAndNavigation() {
        var queue = WordPlaylistQueue(
            items: [
                PlaylistWordItem(id: "1", russian: "книга", meaningZh: "书"),
                PlaylistWordItem(id: "2", russian: "окно", meaningZh: "窗户")
            ],
            isLooping: true
        )
        XCTAssertEqual(queue.currentItem?.id, "1")
        XCTAssertEqual(queue.next()?.id, "2")
        XCTAssertEqual(queue.next()?.id, "1")
        XCTAssertEqual(queue.previous()?.id, "2")

        queue.isLooping = false
        XCTAssertNil(queue.next())
    }

    func testListeningSpeedStorePersistsAndReadsNSNumber() {
        let suiteName = "pangyi.listening.speed.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(ListeningSpeedStore.loadRate(defaults: defaults), ListeningSpeedStore.defaultRate, accuracy: 0.001)
        ListeningSpeedStore.saveRate(0.38, defaults: defaults)
        XCTAssertEqual(ListeningSpeedStore.loadRate(defaults: defaults), 0.38, accuracy: 0.001)
        defaults.set(NSNumber(value: 0.55), forKey: ListeningSpeedStore.storageKey)
        XCTAssertEqual(ListeningSpeedStore.loadRate(defaults: defaults), 0.55, accuracy: 0.001)
    }

    func testDictationMistakesStorePersistsAndRemovesOnCorrect() {
        let suiteName = "pangyi.dictation.mistakes.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertTrue(DictationMistakesStore.load(defaults: defaults).isEmpty)
        _ = DictationMistakesStore.recordWrong(itemID: "wb-1", defaults: defaults)
        _ = DictationMistakesStore.recordWrong(itemID: "ls-2", defaults: defaults)
        _ = DictationMistakesStore.recordWrong(itemID: "wb-1", defaults: defaults)
        XCTAssertEqual(DictationMistakesStore.load(defaults: defaults), ["wb-1", "ls-2"])

        _ = DictationMistakesStore.remove(itemID: "wb-1", defaults: defaults)
        XCTAssertEqual(DictationMistakesStore.load(defaults: defaults), ["ls-2"])
    }

    func testMixedSpeechSpeedStoreUsesDistinctKeyFromListeningSpeedStore() {
        XCTAssertNotEqual(MixedSpeechSpeedStore.storageKey, ListeningSpeedStore.storageKey)
        let suiteName = "pangyi.mixed.speed.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        ListeningSpeedStore.saveRate(0.35, defaults: defaults)
        MixedSpeechSpeedStore.saveRate(0.52, defaults: defaults)
        XCTAssertEqual(ListeningSpeedStore.loadRate(defaults: defaults), 0.35, accuracy: 0.001)
        XCTAssertEqual(MixedSpeechSpeedStore.loadRate(defaults: defaults), 0.52, accuracy: 0.001)
    }

    func testDictationEvaluatorIgnoresStressYoAndPunctuation() {
        let report = WordLevelDictationEvaluator.evaluate(expected: "Ёлка, море́ и дом!", actual: "елка и море")
        XCTAssertEqual(report.expectedCount, 4)
        XCTAssertEqual(report.matchedCount, 3)
        XCTAssertEqual(report.missedWords, ["дом"])
        XCTAssertEqual(report.accuracy, 0.75, accuracy: 0.001)
    }
}
