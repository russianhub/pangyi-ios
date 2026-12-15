import XCTest
@testable import PangyiCore

final class RussianToolsEngineTests: XCTestCase {
    func testPalladiusNameTransliteration() {
        XCTAssertEqual(RussianToolsEngine.transliteratePinyinName("Li Ming"), "Ли Мин")
        XCTAssertEqual(RussianToolsEngine.transliteratePinyinName("Wang Fang"), "Ван Фан")
    }

    func testSyllablesAndRoughIPA() {
        let syl = RussianToolsEngine.splitSyllables("молоко\u{0301}")
        XCTAssertEqual(syl.count, 3)
        let ipa = RussianToolsEngine.roughIPA("молоко\u{0301}")
        XCTAssertTrue(ipa.contains("ˈo"))
        XCTAssertTrue(ipa.contains("ɐ"))
    }
}
