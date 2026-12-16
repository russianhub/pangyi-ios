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

    func testLocalBackupBundleSchemaVersionAndUnknownFieldTolerance() throws {
        let bundle = LocalBackupBundle.make(items: [], checkInDates: ["2026-12-15"], teams: [])
        XCTAssertEqual(bundle.schemaVersion, LocalBackupBundle.currentSchemaVersion)

        let incomingJSON = """
        {
          "version": 1,
          "schemaVersion": 2,
          "exportedAt": "2026-12-15T00:00:00Z",
          "deviceOnly": true,
          "unknownFutureField": "should-be-ignored",
          "items": [],
          "checkInDates": ["2026-12-12", "2026-12-14"],
          "teams": []
        }
        """
        let decoded = try LocalBackupBundle.decode(from: Data(incomingJSON.utf8))
        XCTAssertEqual(decoded.schemaVersion, 2)
        let merged = LocalCommunityEngine.mergeCheckInDateSets(local: ["2026-12-15"], incoming: decoded.checkInDates)
        XCTAssertEqual(merged, ["2026-12-12", "2026-12-14", "2026-12-15"])
    }
}
