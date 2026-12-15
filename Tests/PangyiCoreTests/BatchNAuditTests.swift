import XCTest
@testable import PangyiCore

final class BatchNAuditTests: XCTestCase {
    func testOfflineNoticeAndCoreTypesAvailable() {
        XCTAssertTrue(LocalCommunityEngine.offlineNoticeZh.contains("未连接服务器"))
        XCTAssertFalse(RussianAlphabet.canonicalUppercaseOrder.isEmpty)
    }
}
