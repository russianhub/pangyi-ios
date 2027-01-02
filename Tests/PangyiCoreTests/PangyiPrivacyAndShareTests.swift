import XCTest
@testable import PangyiCore

final class PangyiPrivacyAndShareTests: XCTestCase {
    func testPrivacyDlpGuard() {
        XCTAssertTrue(PangyiPrivacyDlpGuard.luhnCheck("4532015112830366"))
        XCTAssertFalse(PangyiPrivacyDlpGuard.luhnCheck("4532015112830367"))
        XCTAssertTrue(PangyiPrivacyDlpGuard.classify("Доброе утро").allowPublicCache)
        XCTAssertTrue(PangyiPrivacyDlpGuard.classify("联系 user@example.com").reasons.contains("EMAIL"))
        XCTAssertTrue(PangyiPrivacyDlpGuard.classify("ИНН 7707083893").reasons.contains("RU_GOV_ID"))
        XCTAssertTrue(PangyiPrivacyDlpGuard.classify("Цена с НДС 1000").reasons.contains("PRIVATE_BUSINESS_OR_DOC"))
    }

    func testShareIntakeGuard() {
        XCTAssertFalse(PangyiShareIntakeGuard.sanitize("   ").accepted)
        let res = PangyiShareIntakeGuard.sanitize("链接 https://example.com/a 邮箱 a@b.com +79991234567")
        XCTAssertTrue(res.accepted)
        XCTAssertTrue(res.autoFetchBlocked)
        XCTAssertEqual(res.detectedUrls, ["https://example.com/a"])
        XCTAssertEqual(res.redactedCount, 2)
        XCTAssertTrue(res.displayText.contains("[REDACTED_EMAIL]"))
        XCTAssertTrue(res.displayText.contains("[REDACTED_PHONE]"))
    }
}
