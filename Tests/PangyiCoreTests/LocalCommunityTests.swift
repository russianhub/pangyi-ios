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

    func testLocalBackupBundleRoundTripAndCheckInMerge() throws {
        let items = [StudyItem(id: "w1", kind: .word, russianText: "книга", chineseMeaning: "书")]
        let teams = [LocalTeamGoal(id: "t1", name: "测试组", targetWords: 30, noteZh: "本地")]
        let bundle = LocalBackupBundle.make(items: items, checkInDates: ["2026-12-14", "2026-12-15"], teams: teams)
        let data = Data(bundle.encodedJSON().utf8)
        let decoded = try LocalBackupBundle.decode(from: data)
        XCTAssertEqual(decoded.items.count, 1)
        XCTAssertEqual(decoded.checkInDates, ["2026-12-14", "2026-12-15"])
        XCTAssertEqual(decoded.teams.count, 1)
    }
}
