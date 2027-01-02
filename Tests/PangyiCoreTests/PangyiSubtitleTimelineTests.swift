import XCTest
@testable import PangyiCore

final class PangyiSubtitleTimelineTests: XCTestCase {
    func testTimelineClampsNegativeAndDetectsOverlap() {
        let res = PangyiSubtitleTimelineHelper.validateTimeline([
            .init(id: 1, startMs: 1000, endMs: 800, text: "neg"),
            .init(id: 2, startMs: 1100, endMs: 2500, text: "overlap")
        ])
        XCTAssertEqual(res.clampedCount, 1)
        XCTAssertEqual(res.overlaps.count, 1)
        XCTAssertEqual(res.overlaps[0].prevId, 1)
    }

    func testBilingualAlignmentAndStorageGuard() {
        let ru = [PangyiSubtitleTimelineHelper.Cue(id: 1, startMs: 1000, endMs: 2000, text: "Привет")]
        let zhOk = [PangyiSubtitleTimelineHelper.Cue(id: 1, startMs: 1150, endMs: 2100, text: "你好")]
        let zhBad = [PangyiSubtitleTimelineHelper.Cue(id: 1, startMs: 1600, endMs: 2500, text: "你好")]
        XCTAssertTrue(PangyiSubtitleTimelineHelper.isBilingualAligned(ruCues: ru, zhCues: zhOk))
        XCTAssertFalse(PangyiSubtitleTimelineHelper.isBilingualAligned(ruCues: ru, zhCues: zhBad))

        let storage = PangyiSubtitleTimelineHelper.checkStorage(requiredBytes: 100_000_000, availableBytes: 90_000_000, interrupted: true)
        XCTAssertFalse(storage.allowed)
        XCTAssertTrue(storage.shouldCleanupPartialFiles)
        XCTAssertGreaterThan(storage.shortfallBytes, 0)
    }
}
