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

    func testWidgetThemeAndDailySentence() {
        let suite = UserDefaults(suiteName: "pangyi.test.widget.\(UUID().uuidString)")!
        XCTAssertEqual(StudyRecordsEngine.loadWidgetTheme(defaults: suite), "ocean")
        StudyRecordsEngine.saveWidgetTheme("sunset", defaults: suite)
        XCTAssertEqual(StudyRecordsEngine.loadWidgetTheme(defaults: suite), "sunset")

        let cal = Calendar(identifier: .gregorian)
        let d1 = cal.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let s1 = StudyRecordsEngine.dailySentence(for: d1, calendar: cal)
        XCTAssertFalse(s1.ru.isEmpty)
        XCTAssertFalse(s1.zh.isEmpty)
    }

    func testDailyActivityRecent14DaysAndCheckInGuards() {
        let suite = UserDefaults(suiteName: "pangyi.test.activity.\(UUID().uuidString)")!
        let cal = Calendar(identifier: .gregorian)
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 15))!
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!

        XCTAssertTrue(StudyRecordsEngine.canRecordCheckIn(for: today, today: today, calendar: cal))
        XCTAssertFalse(StudyRecordsEngine.canRecordCheckIn(for: yesterday, today: today, calendar: cal))

        let updated = StudyRecordsEngine.recordDailyStudyActivity(count: 3, date: today, defaults: suite, calendar: cal)
        let bars = StudyRecordsEngine.recent14DayActivity(activity: updated, today: today, calendar: cal)
        XCTAssertEqual(bars.count, 14)
        XCTAssertEqual(bars.last?.isToday, true)
        XCTAssertEqual(bars.last?.count, 3)
        let todayKey = StudyRecordsEngine.dayKey(for: today, calendar: cal)
        XCTAssertEqual(StudyRecordsEngine.loadDailyStudyActivity(defaults: suite)[todayKey], 3)
        let again = StudyRecordsEngine.recordDailyStudyActivity(count: 2, date: today, defaults: suite, calendar: cal)
        XCTAssertEqual(again[todayKey], 5)

        let shareZh = StudyRecordsEngine.makeCheckInShareText(streak: 5, totalDays: 12, ru: false)
        XCTAssertTrue(shareZh.contains("5"))
        XCTAssertFalse(shareZh.contains("http"))

        let summary = StudyStatisticsSummary(totalSaved: 50, wordCount: 40, sentenceCount: 10, dueCount: 2, masteredCount: 12, totalReviews: 60, checkInDays: 15, currentStreak: 14)
        let rewards = StudyRecordsEngine.computeRewards(summary: summary, checkedInToday: true)
        XCTAssertGreaterThanOrEqual(rewards.count, 11)
        XCTAssertTrue(rewards.first(where: { $0.id == "reward-save-50" })?.isCompleted == true)
        XCTAssertTrue(rewards.first(where: { $0.id == "reward-streak-14" })?.isCompleted == true)
        XCTAssertTrue(rewards.first(where: { $0.id == "reward-reviews-50" })?.isCompleted == true)
        XCTAssertTrue(rewards.first(where: { $0.id == "reward-master-10" })?.isCompleted == true)
    }

    func testLastOpenedFeatureAndCurrentWeekTotal() {
        let suiteName = "pangyi.records.r21.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        defer { suite.removePersistentDomain(forName: suiteName) }

        XCTAssertNil(StudyRecordsEngine.loadLastOpenedFeature(defaults: suite))
        StudyRecordsEngine.saveLastOpenedFeature("phonics", defaults: suite)
        XCTAssertEqual(StudyRecordsEngine.loadLastOpenedFeature(defaults: suite), "phonics")

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 10))!
        let activity = [StudyRecordsEngine.dayKey(for: today, calendar: cal): 6]
        XCTAssertEqual(StudyRecordsEngine.currentWeekTotal(activity: activity, today: today, calendar: cal), 6)
        XCTAssertEqual(
            StudyRecordsEngine.computeLocalPoints(
                checkInDates: ["2026-12-14", "2026-12-15", "2026-12-15"],
                dailyActivity: ["2026-12-14": 3, "2026-12-15": 6]
            ),
            2 * 20 + 9 * 5
        )
    }

    func testMonthGridDaysHighlightsCheckedInDates() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 10))!
        let grid = StudyRecordsEngine.monthGridDays(
            year: 2026,
            month: 12,
            checkInDates: ["2026-12-01", "2026-12-16"],
            today: today,
            calendar: cal
        )
        XCTAssertEqual(grid.days.count, 31)
        XCTAssertTrue(grid.days.first(where: { $0.dayNumber == 1 })?.isCheckedIn == true)
        XCTAssertTrue(grid.days.first(where: { $0.dayNumber == 16 })?.isToday == true)
        XCTAssertTrue(grid.days.first(where: { $0.dayNumber == 2 })?.isCheckedIn == false)
    }

    func testPangyiDeepLinkParsesAllowedRoutesAndRejectsInvalidOnes() {
        let allowed: Set<String> = ["translate", "grammar", "wordbooks"]
        XCTAssertEqual(
            PangyiDeepLink.parse(URL(string: "pangyi://tab/review")!, allowedFeatureIDs: allowed),
            .tab("review")
        )
        XCTAssertEqual(
            PangyiDeepLink.parse(URL(string: "pangyi://feature/grammar")!, allowedFeatureIDs: allowed),
            .feature("grammar")
        )
        XCTAssertNil(PangyiDeepLink.parse(URL(string: "https://example.com/feature/grammar")!, allowedFeatureIDs: allowed))
        XCTAssertNil(PangyiDeepLink.parse(URL(string: "pangyi://feature/unknown")!, allowedFeatureIDs: allowed))
        XCTAssertNil(PangyiDeepLink.parse(URL(string: "pangyi://tab/admin")!, allowedFeatureIDs: allowed))
    }
}
