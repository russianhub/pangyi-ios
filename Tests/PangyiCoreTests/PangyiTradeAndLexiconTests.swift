import XCTest
@testable import PangyiCore

final class PangyiTradeAndLexiconTests: XCTestCase {
    func testFalseFriendsLookup() {
        let ff = PangyiTradeAndLexiconHelper.lookupFalseFriend("магазин")
        XCTAssertEqual(ff?.rightZh, "商店")
        XCTAssertEqual(ff?.wrongZh, "杂志")
        XCTAssertNil(PangyiTradeAndLexiconHelper.lookupFalseFriend("книга"))
    }

    func testIncotermsCustomsAndPostal() {
        let cif = PangyiTradeAndLexiconHelper.lookupIncoterm("cif")
        XCTAssertEqual(cif?.freightBy, "seller")
        XCTAssertEqual(cif?.insuranceBy, "seller")
        XCTAssertTrue(PangyiTradeAndLexiconHelper.customsChecklist(incoterm: "CIF").contains { $0.contains("Insurance") })
        XCTAssertTrue(PangyiTradeAndLexiconHelper.isValidRussianPostalCode("101000"))
        XCTAssertFalse(PangyiTradeAndLexiconHelper.isValidRussianPostalCode("1010"))
    }
}
