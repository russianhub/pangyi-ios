import XCTest

final class PangyiUITests: XCTestCase {
    @MainActor
    func testLearningDirectoryAndPracticeWithoutNetwork() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launch()
        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()
        let translation = app.buttons["feature.translate"].firstMatch
        XCTAssertTrue(translation.waitForExistence(timeout: 5))
        translation.tap()
        let stress = app.buttons["quick.stress"].firstMatch
        XCTAssertTrue(stress.waitForExistence(timeout: 5))
        stress.tap()
        let answer = app.buttons["lesson.answer.0"].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.tap()
        let next = app.buttons["lesson.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        app.tabBars.buttons["词典"].tap()
        app.tabBars.buttons["翻译"].tap()
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
    }

    @MainActor
    func testSingleTapTranslationKeepsTextOnTimeout() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_TIMEOUT"] = "1"
        app.launch()
        let input = app.descendants(matching: .any)["translation.input"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        input.tap()
        input.typeText("123")
        let submit = app.buttons["translation.submit"]
        XCTAssertTrue(submit.isEnabled)
        submit.tap()
        XCTAssertTrue(app.descendants(matching: .any)["translation.error"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(input.value as? String, "123")
        XCTAssertEqual(submit.label, "重新翻译")
        XCTAssertTrue(submit.isEnabled)

        app.tabBars.buttons["我的"].tap()
        let check = app.buttons["service.check"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        check.tap()
        XCTAssertTrue(app.staticTexts["连接超时"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testTabsAndRussianInterfaceWithoutBackend() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launch()

        let tabs = app.tabBars
        XCTAssertTrue(tabs.buttons["翻译"].waitForExistence(timeout: 10))
        let submit = app.buttons["translation.submit"]
        XCTAssertTrue(submit.exists)
        XCTAssertFalse(submit.isEnabled)
        tabs.buttons["词典"].tap()
        XCTAssertTrue(app.staticTexts["开发服务尚未接入"].exists)
        tabs.buttons["复习"].tap()
        XCTAssertTrue(app.staticTexts["暂无复习卡片"].waitForExistence(timeout: 5))
        tabs.buttons["我的"].tap()
        let languagePicker = app.buttons["settings.interfaceLanguage"]
        XCTAssertTrue(languagePicker.waitForExistence(timeout: 5))
        languagePicker.tap()
        app.buttons["俄语"].tap()
        XCTAssertTrue(tabs.buttons["Профиль"].waitForExistence(timeout: 5))
    }
}
