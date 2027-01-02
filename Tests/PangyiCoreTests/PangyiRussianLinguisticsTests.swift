import XCTest
@testable import PangyiCore

final class PangyiRussianLinguisticsTests: XCTestCase {
    func testDevoicingPrepositionsAndAbbreviations() {
        XCTAssertEqual(PangyiRussianLinguisticsHelper.wordFinalDevoicedConsonant("дуб"), "п")
        XCTAssertEqual(PangyiRussianLinguisticsHelper.lookupPrepositionCases("без"), ["genitive"])
        XCTAssertTrue(PangyiRussianLinguisticsHelper.expandAbbreviation("т. д.")?.contains("так далее") == true)
    }

    func testEssayOrthographyChecks() {
        let codes = PangyiRussianLinguisticsHelper.annotateEssayOrthography("я знаю что это тест , ok")
        XCTAssertTrue(codes.contains("SPACE_BEFORE_COMMA"))
        XCTAssertTrue(codes.contains("MISSING_COMMA_CHTO"))
    }
}
