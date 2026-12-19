import XCTest
@testable import PangyiCore

final class AuthAndArenaEngineTests: XCTestCase {
    func testTransSiberianStationsProgression() {
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 0), .vladivostok)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 60 * 60), .baikal)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 180 * 60), .ural)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 420 * 60), .kazan)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 900 * 60), .spb)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 1800 * 60), .moscow)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 3600 * 60), .baikonur)

        let st = TransSiberianStation.baikal
        XCTAssertEqual(st.nextStation, .ural)
        XCTAssertEqual(st.minutesToNext(totalSeconds: 90 * 60), 90)
        XCTAssertEqual(st.progressToNext(totalSeconds: 120 * 60), 0.5, accuracy: 0.001)
    }

    func testStudyFocusTrackerAntiAFK() {
        let suite = "pangyi.test.focus.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let tracker = StudyFocusTracker(defaults: defaults)
        let t0 = Date(timeIntervalSince1970: 1_750_000_000)

        // No interaction yet -> tick is paused
        XCTAssertFalse(tracker.tick(now: t0))

        // User interacts in review mode
        tracker.recordInteraction(activity: .review, at: t0)
        XCTAssertTrue(tracker.tick(now: t0.addingTimeInterval(20)))
        XCTAssertEqual(tracker.todaySeconds(on: t0), 20)
        XCTAssertEqual(tracker.activeActivity, .review)

        // User goes AFK for 120 seconds (> 90s threshold) -> auto-paused, zero added!
        XCTAssertFalse(tracker.tick(now: t0.addingTimeInterval(120)))
        XCTAssertEqual(tracker.todaySeconds(on: t0), 20)

        // Consume & restore pending sync seconds
        let pending = tracker.consumePendingSyncSeconds()
        XCTAssertEqual(pending, 20)
        XCTAssertEqual(tracker.consumePendingSyncSeconds(), 0)
        tracker.restorePendingSyncSeconds(pending)
        XCTAssertEqual(tracker.consumePendingSyncSeconds(), 20)
    }

    func testAuthSessionStorePersistence() {
        let suite = "pangyi.test.auth.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertNil(AuthSessionStore.load(defaults: defaults))
        let payload = AuthSessionPayload(
            token: "jwt.test.token",
            user: AuthUserProfile(
                id: "u_1",
                username: "ivan",
                email: "ivan@example.com",
                displayName: "伊万",
                avatarId: "bear",
                studyGoal: "trki"
            ),
            stats: AuthStudyStats(
                todaySeconds: 1200,
                weekSeconds: 4800,
                totalSeconds: 7200,
                activeDays: 4,
                station: AuthStationPayload.from(totalSeconds: 7200)
            )
        )
        AuthSessionStore.save(payload, defaults: defaults)
        XCTAssertEqual(AuthSessionStore.load(defaults: defaults), payload)
        AuthSessionStore.clear(defaults: defaults)
        XCTAssertNil(AuthSessionStore.load(defaults: defaults))
    }

    func testFallbackLeaderboardRanksAndComputesChaseGap() {
        let board = StudyArenaFallbackBuilder.build(
            scope: .today,
            goal: .all,
            meUser: nil,
            myTodaySeconds: 40 * 60, // 40 min -> right behind 41 min peer_kazan
            myWeekSeconds: 120 * 60,
            myTotalSeconds: 120 * 60,
            myActivity: .flashcard,
            cheeredIds: ["peer_kazan"],
            ru: false
        )

        XCTAssertTrue(board.isOfflineFallback)
        XCTAssertNotNil(board.myEntry)
        XCTAssertEqual(board.nextTargetName, "喀山拉手风琴的陈")
        XCTAssertEqual(board.nextTargetGapSeconds, 120) // 41*60 - 40*60 + 60 = 120s
        let kazan = board.entries.first { $0.userId == "peer_kazan" }
        XCTAssertEqual(kazan?.cheeredByMeToday, true)
    }
}
