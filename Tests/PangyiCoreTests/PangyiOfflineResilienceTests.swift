import XCTest
@testable import PangyiCore

final class PangyiOfflineResilienceTests: XCTestCase {
    func testOfflineFallbackFontAndA11y() {
        let stale = PangyiOfflineResilienceHelper.resolveOfflineFallback(
            networkAvailable: false,
            hasLocalCache: true,
            cacheAgeMs: 10 * 86_400_000
        )
        XCTAssertEqual(stale.source, "local_cache")
        XCTAssertTrue(stale.staleWarning)

        let font = PangyiOfflineResilienceHelper.computeDynamicFontScale(basePt: 16, scaleFactor: 1.6)
        XCTAssertTrue(font.expandToFullPage)

        let msg = PangyiOfflineResilienceHelper.a11yStatusAnnouncement(status: "error", errorCode: "E429", locale: "ru")
        XCTAssertTrue(msg.contains("E429"))
    }

    func testRolloutBucketingIsDeterministic() {
        let b1 = PangyiOfflineResilienceHelper.deterministicRolloutBucket(userId: "user-42")
        let b2 = PangyiOfflineResilienceHelper.deterministicRolloutBucket(userId: "user-42")
        XCTAssertEqual(b1, b2)
        XCTAssertFalse(PangyiOfflineResilienceHelper.isUserInRollout(userId: "user-42", percentage: 0))
        XCTAssertTrue(PangyiOfflineResilienceHelper.isUserInRollout(userId: "user-42", percentage: 100))
    }
}
