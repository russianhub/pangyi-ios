import XCTest

final class PangyiUITests: XCTestCase {
    @MainActor
    func testTabsAndRussianInterfaceWithoutBackend() {
        let app = XCUIApplication()
        app.launchArguments = ["-interfaceLanguage", "chinese"]
        app.launch()

        let tabs = app.tabBars
        XCTAssertTrue(tabs.buttons["翻译"].waitForExistence(timeout: 10))
        let submit = app.buttons["translation.submit"]
        XCTAssertTrue(submit.exists)
        XCTAssertFalse(submit.isEnabled)
        tabs.buttons["词典"].tap()
        XCTAssertTrue(app.staticTexts["开发服务尚未接入"].exists)
        tabs.buttons["复习"].tap()
        XCTAssertTrue(app.staticTexts["复习尚未开放"].exists)
        tabs.buttons["我的"].tap()
        let languagePicker = app.buttons["settings.interfaceLanguage"]
        XCTAssertTrue(languagePicker.waitForExistence(timeout: 5))
        languagePicker.tap()
        app.buttons["俄语"].tap()
        XCTAssertTrue(tabs.buttons["Профиль"].waitForExistence(timeout: 5))
    }
}
