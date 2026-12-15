import XCTest
@testable import PangyiCore

final class LocalCommunityTests: XCTestCase {
    func testLocalBackupAndRankingAreDeviceOnly() {
        let items = [StudyItem(id: "w1", kind: .word, russianText: "мир", chineseMeaning: "世界")]
        let snap = LocalBackupSummary.make(items: items, checkInDates: ["2026-12-15"])
        XCTAssertTrue(snap.deviceOnly)
        XCTAssertEqual(snap.savedItemsCount, 1)
        XCTAssertEqual(snap.checkInDaysCount, 1)

        let ranking = LocalCommunityEngine.buildLocalRanking(items: items, checkInDates: ["2026-12-15"])
        XCTAssertEqual(ranking.count, 4)
        XCTAssertEqual(ranking.filter(\.isCurrentUser).count, 1)
    }
}
