import XCTest
@testable import PangyiCore

final class PangyiStudyPacingTests: XCTestCase {
    func testSmoothReviewBacklogCapsDailyLoad() {
        let plan = PangyiStudyPacingHelper.smoothReviewBacklog(
            dueDays: Array(repeating: 1, count: 12),
            dailyCap: 5,
            horizonDays: 3
        )
        XCTAssertEqual(plan.dailyCounts, [5, 5, 2])
        XCTAssertEqual(plan.overflowCount, 0)
    }

    func testStreakFreezeRhythmAndMastery() {
        let streak = PangyiStudyPacingHelper.evaluateStreakWithFreeze(activeEpochDays: [100, 102, 103], freezeTokens: 1)
        XCTAssertEqual(streak.streak, 3)
        XCTAssertEqual(streak.freezesUsed, 1)

        let rhythm = PangyiStudyPacingHelper.shadowingPaceScore(targetDurationMs: 2000, actualDurationMs: 2050)
        XCTAssertEqual(rhythm.paceLabel, "good")
        XCTAssertGreaterThanOrEqual(rhythm.score, 95)

        let mastery = PangyiStudyPacingHelper.weightedMasteryScore(accuracy: 0.9, retentionRate: 0.85, speedFactor: 0.9)
        XCTAssertGreaterThanOrEqual(mastery, 80)
    }
}
