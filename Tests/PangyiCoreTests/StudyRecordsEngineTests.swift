import XCTest
@testable import PangyiCore

final class StudyRecordsEngineTests: XCTestCase {
    func testStatisticsAndRewardsComputeFromLocalRecords() {
        let items = [
            StudyItem(id: "w1", kind: .word, russianText: "дом", chineseMeaning: "房子", reviewState: ReviewState(dueAt: Date(), streak: 3)),
            StudyItem(id: "w2", kind: .word, russianText: "книга", chineseMeaning: "书", reviewState: ReviewState(dueAt: Date(), streak: 1)),
            StudyItem(id: "s1", kind: .sentence, russianText: "Привет!", chineseMeaning: "你好！", reviewState: ReviewState(dueAt: Date(), streak: 0))
        ]
        let cal = Calendar(identifier: .gregorian)
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 15))!
        let dates = ["2026-12-13", "2026-12-14", "2026-12-15"]
        let summary = StudyRecordsEngine.computeStatistics(items: items, dueItems: [items[1]], checkInDates: dates, today: today, calendar: cal)
        XCTAssertEqual(summary.totalSaved, 3)
        XCTAssertEqual(summary.wordCount, 2)
        XCTAssertEqual(summary.sentenceCount, 1)
        XCTAssertEqual(summary.dueCount, 1)
        XCTAssertEqual(summary.masteredCount, 1)
        XCTAssertEqual(summary.currentStreak, 3)

        let rewards = StudyRecordsEngine.computeRewards(summary: summary, checkedInToday: true)
        XCTAssertTrue(rewards.first(where: { $0.id == "reward-streak-3" })?.isCompleted == true)
        XCTAssertTrue(rewards.first(where: { $0.id == "reward-checkin-today" })?.isCompleted == true)
    }

    func testWidgetSnapshotEncodesJSON() {
        let snap = WidgetSnapshot(savedCount: 10, dueCount: 2, streakDays: 4, checkedInToday: true, updatedAtISO: "2026-12-15T12:00:00Z")
        let json = snap.encodedJSON()
        XCTAssertTrue(json.contains("\"dueCount\" : 2") || json.contains("\"dueCount\":2"))
    }
}
