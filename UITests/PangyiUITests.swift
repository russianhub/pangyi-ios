import XCTest

final class PangyiUITests: XCTestCase {
    @MainActor
    func testMorphologyPracticeAndFormsSearch() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_MORPHOLOGY"] = "1"
        app.launch()

        let stressEntry = app.buttons["quick.stress"].firstMatch
        XCTAssertTrue(stressEntry.waitForExistence(timeout: 12))
        stressEntry.tap()

        let start = app.buttons["morphology.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        if !start.isHittable { app.swipeUp() }
        let practiceShot = XCTAttachment(screenshot: app.screenshot())
        practiceShot.name = "MorphologyPractice"
        practiceShot.lifetime = .keepAlways
        add(practiceShot)
        start.tap()

        let option = app.buttons["morphology.option.0"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 8))
        for _ in 0..<3 {
            if option.isHittable { break }
            app.swipeUp()
        }
        option.tap()

        let next = app.buttons["morphology.next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 6))
        for _ in 0..<3 {
            if next.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(next.isEnabled)
        next.tap()

        // Navigate back to Home, open Learning Hub -> Forms, and verify table & homograph search
        app.navigationBars.buttons.firstMatch.tap()
        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 8))
        hub.tap()

        let forms = app.buttons["feature.forms"].firstMatch
        for _ in 0..<4 {
            if forms.waitForExistence(timeout: 2) && forms.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(forms.exists)
        forms.tap()

        let kniga = app.buttons["morphology.table.kniga"].firstMatch
        XCTAssertTrue(kniga.waitForExistence(timeout: 10))
        let formsShot = XCTAttachment(screenshot: app.screenshot())
        formsShot.name = "MorphologyForms"
        formsShot.lifetime = .keepAlways
        add(formsShot)

        let search = app.textFields["morphology.search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 6))
        search.tap()
        search.typeText("замок")

        XCTAssertTrue(app.buttons["morphology.table.zamok-castle"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["morphology.table.zamok-lock"].firstMatch.waitForExistence(timeout: 6))
    }

    @MainActor
    func testGrammarLessonAndFeedback() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_GRAMMAR"] = "1"
        app.launch()
        let entry = app.buttons["quick.grammar"].firstMatch
        for _ in 0..<3 {
            if entry.waitForExistence(timeout: 4) && entry.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        entry.tap()
        let start = app.buttons["grammar.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Grammar"
        shot.lifetime = .keepAlways
        add(shot)
        start.tap()
        let option = app.buttons["grammar.option.0"].firstMatch
        if !option.waitForExistence(timeout: 5), start.exists && start.isHittable {
            start.tap()
        }
        XCTAssertTrue(option.waitForExistence(timeout: 8))
        for _ in 0..<3 {
            if option.isHittable { break }
            app.swipeUp()
        }
        option.tap()
        XCTAssertTrue(app.buttons["grammar.next"].firstMatch.waitForExistence(timeout: 6))
    }

    @MainActor
    func testWordBookFlashcardsResume() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_WORDBOOKS"] = "1"
        app.launch()
        func tap(_ id: String) {
            let button = app.buttons[id].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 12))
            if !button.isHittable { app.swipeUp() }
            button.tap()
        }
        tap("home.wordbooks")
        XCTAssertTrue(app.buttons["wordbooks.start"].firstMatch.waitForExistence(timeout: 10))
        let shelf = XCTAttachment(screenshot: app.screenshot())
        shelf.name = "WordBooks"
        shelf.lifetime = .keepAlways
        add(shelf)
        tap("wordbooks.start")
        tap("wordbooks.reveal")
        tap("wordbooks.known")
        let second = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "本轮第 2 /")).firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        tap("wordbooks.start")
        XCTAssertTrue(second.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAlphabetCourse() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_ALPHABET"] = "1"
        app.launch()
        let alphabet = app.buttons["quick.alphabet"].firstMatch
        for _ in 0..<3 {
            if alphabet.waitForExistence(timeout: 4) && alphabet.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(alphabet.waitForExistence(timeout: 8))
        alphabet.tap()
        let first = app.buttons["alphabet.letter.1"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "Alphabet"
        home.lifetime = .keepAlways
        add(home)
        first.tap()
        XCTAssertTrue(app.navigationBars["1 / 33"].waitForExistence(timeout: 6))
    }

    @MainActor
    private func openTranslatorFromHome(_ app: XCUIApplication) {
        let translate = app.buttons["home.translate"].firstMatch
        XCTAssertTrue(translate.waitForExistence(timeout: 12))
        translate.tap()
    }

    @MainActor
    func testLearningDirectoryAndPracticeWithoutNetwork() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launch()
        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["quick.stress"].firstMatch.waitForExistence(timeout: 5))
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "Pangyi-Study-Home"
        home.lifetime = .keepAlways
        add(home)
        hub.tap()
        let translation = app.buttons["feature.translate"].firstMatch
        XCTAssertTrue(translation.waitForExistence(timeout: 5))
        translation.tap()
        XCTAssertTrue(app.buttons["translation.submit"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let stress = app.buttons["quick.stress"].firstMatch
        XCTAssertTrue(stress.waitForExistence(timeout: 5))
        stress.tap()
        // Without network / morphology fixture, fallback offers retry and 4-question stress demo
        let demo = app.buttons["morphology.demo"].firstMatch
        XCTAssertTrue(demo.waitForExistence(timeout: 6))
        demo.tap()
        let answer = app.buttons["lesson.answer.0"].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.tap()
        let next = app.buttons["lesson.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        app.tabBars.buttons["学习"].tap()
        app.tabBars.buttons["首页"].tap()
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
        openTranslatorFromHome(app)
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
        XCTAssertTrue(tabs.buttons["首页"].waitForExistence(timeout: 10))
        openTranslatorFromHome(app)
        let submit = app.buttons["translation.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertFalse(submit.isEnabled)
        tabs.buttons["学习"].tap()
        XCTAssertTrue(app.buttons["learn.wordbooks"].waitForExistence(timeout: 5))
        tabs.buttons["复习"].tap()
        XCTAssertTrue(app.staticTexts["暂无复习卡片"].waitForExistence(timeout: 5))
        tabs.buttons["我的"].tap()
        let languagePicker = app.buttons["settings.interfaceLanguage"]
        XCTAssertTrue(languagePicker.waitForExistence(timeout: 5))
        languagePicker.tap()
        app.buttons["俄语"].tap()
        XCTAssertTrue(tabs.buttons["Профиль"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testQuickLookupConsentAndManualQuery() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launch()

        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()

        let lookup = app.buttons["feature.lookup"].firstMatch
        for _ in 0..<4 {
            if lookup.waitForExistence(timeout: 2) && lookup.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(lookup.exists)
        lookup.tap()

        let wordField = app.textFields["lookup.wordInput"].firstMatch
        XCTAssertTrue(wordField.waitForExistence(timeout: 6))
        let searchButton = app.buttons["lookup.searchButton"].firstMatch
        XCTAssertTrue(searchButton.waitForExistence(timeout: 6))
        XCTAssertFalse(searchButton.isEnabled)
    }

    @MainActor
    func testListeningDictationAndMixedSpeechRoutes() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_LISTENING"] = "1"
        app.launch()

        let listen = app.buttons["home.listen"].firstMatch
        XCTAssertTrue(listen.waitForExistence(timeout: 12))
        listen.tap()
        XCTAssertTrue(app.buttons["listening.dialogue.dlg-clinic"].firstMatch.waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()

        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 8))
        hub.tap()
        let dictation = app.buttons["feature.dictation"].firstMatch
        for _ in 0..<5 {
            if dictation.waitForExistence(timeout: 2) && dictation.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(dictation.exists)
        dictation.tap()
        XCTAssertTrue(app.buttons["dictation.play"].firstMatch.waitForExistence(timeout: 6))
    }

    @MainActor
    func testReadingArticlesNotesAndNewsRoutes() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_READING"] = "1"
        app.launch()

        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()

        let articles = app.buttons["feature.articles"].firstMatch
        for _ in 0..<5 {
            if articles.waitForExistence(timeout: 2) && articles.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(articles.exists)
        articles.tap()
        XCTAssertTrue(app.buttons["article.a1-morning-tea"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_SPEAKING"] = "1"
        app.launchEnvironment["PANGYI_TEST_EXAMS"] = "1"
        app.launchEnvironment["PANGYI_TEST_LEXICON"] = "1"
        app.launchEnvironment["PANGYI_TEST_ASSIST"] = "1"
        app.launchEnvironment["PANGYI_TEST_RESOURCES"] = "1"
        app.launch()
        return app
    }

    @MainActor
    private func launchHubWithFixtures() -> XCUIApplication {
        let app = launchApp()
        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()
        return app
    }

    @MainActor
    private func isTappableRow(_ el: XCUIElement, in app: XCUIApplication) -> Bool {
        guard el.exists && el.isHittable else { return false }
        let frame = el.frame
        guard !frame.isEmpty else { return false }
        return frame.midY > app.frame.height * 0.22 && frame.midY < app.frame.height * 0.89
    }

    @MainActor
    private func dragList(_ app: XCUIApplication, up: Bool) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.72 : 0.30))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.30 : 0.72))
        start.press(forDuration: 0.01, thenDragTo: end)
    }

    @MainActor
    private func openLearningFeature(_ app: XCUIApplication, id: String) {
        let feature = app.buttons["feature.\(id)"].firstMatch
        if !isTappableRow(feature, in: app) {
            for _ in 0..<24 {
                if isTappableRow(feature, in: app) { break }
                if feature.exists && feature.frame.midY <= app.frame.height * 0.22 {
                    dragList(app, up: false)
                } else {
                    dragList(app, up: true)
                }
            }
        }
        if !isTappableRow(feature, in: app) {
            for _ in 0..<12 {
                if isTappableRow(feature, in: app) { break }
                dragList(app, up: false)
            }
        }
        XCTAssertTrue(feature.exists, "Missing feature.\(id)")
        feature.tap()
    }

    @MainActor
    private func verifyEntriesInOrder(_ ids: [String]) {
        let app = launchHubWithFixtures()
        for id in ids {
            openLearningFeature(app, id: id)
            let screen = app.descendants(matching: .any)["screen.\(id)"].firstMatch
            let opened = screen.waitForExistence(timeout: 8)
            XCTAssertTrue(opened, "Missing screen.\(id)")
            if opened {
                app.navigationBars.buttons.firstMatch.tap()
                _ = app.navigationBars["全部功能"].waitForExistence(timeout: 2)
            }
        }
    }

    @MainActor
    func testBatchDToMEntriesOpenTopHalf() {
        verifyEntriesInOrder([
            "alternatives", "camera", "document", "media", "interpret",
            "syntax", "writing", "simultaneous", "aiTranslate", "slavic",
            "roots", "context", "accentMark", "transcription",
            "spelling", "plan", "drills", "games", "phonics", "tutor", "filmWords"
        ])
    }

    @MainActor
    func testBatchDToMEntriesOpenBottomHalf() {
        verifyEntriesInOrder([
            "podcasts", "pronunciation", "dialogue", "scenario",
            "library", "videos",
            "mock", "pastPapers", "topics", "mistakes", "scanQuestion",
            "typing", "cursive", "names", "dialects", "widgets", "statistics", "sync",
            "ranking", "checkIn", "rewards", "teams"
        ])
    }

    @MainActor
    func testHomeAdvancedShortcutsOpen() throws {
        let app = launchApp()
        let shortcuts: [(String, String)] = [
            ("home.scenario", "screen.scenario"),
            ("home.mock", "screen.mock"),
            ("home.plan", "screen.plan"),
            ("home.checkIn", "screen.checkIn")
        ]
        for (buttonID, screenID) in shortcuts {
            let btn = app.buttons[buttonID]
            for _ in 0..<4 where !btn.exists || !btn.isHittable {
                app.swipeUp()
            }
            XCTAssertTrue(btn.waitForExistence(timeout: 6), "Missing home shortcut \(buttonID)")
            btn.tap()
            let screen = app.descendants(matching: .any)[screenID].firstMatch
            XCTAssertTrue(screen.waitForExistence(timeout: 8), "Expected screen \(screenID) for \(buttonID)")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    @MainActor
    func testRounds10To20ListeningAndKnowledgeEntriesOpen() {
        let app = launchHubWithFixtures()
        let ids = ["dictation", "playlist", "mixedSpeech", "knowledge"]
        for id in ids {
            openLearningFeature(app, id: id)
            let screen = app.descendants(matching: .any)["screen.\(id)"].firstMatch
            XCTAssertTrue(screen.waitForExistence(timeout: 8), "Expected screen.\(id)")
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    @MainActor
    func testRounds21To32FavoritesPhonicsTypingAndAccentMarkOpen() {
        verifyEntriesInOrder(["favorites", "phonics", "typing", "accentMark"])
    }

    @MainActor
    func testRounds33To50HubEntriesOpenInOrder() {
        verifyEntriesInOrder(["podcasts", "filmWords", "mock", "plan", "cursive", "names", "slavic"])
    }

    @MainActor
    func testRounds51To68HubEntriesOpenInOrder() {
        verifyEntriesInOrder(["news", "notes", "pastPapers", "dialects"])
    }

    @MainActor
    func testRounds69To84HubEntriesOpenInOrder() {
        verifyEntriesInOrder(["dictation", "pronunciation", "checkIn", "roots"])
    }

    @MainActor
    func testHomeContinueCardWhenPresentUsesLaunchApp() {
        let app = launchApp()
        let continueBtn = app.buttons["home.continue"].firstMatch
        if continueBtn.waitForExistence(timeout: 4) && continueBtn.isHittable {
            continueBtn.tap()
            let back = app.navigationBars.buttons.firstMatch
            if back.waitForExistence(timeout: 5) {
                back.tap()
            }
        }
    }

    @MainActor
    func testRounds85To129HubEntriesOpenInOrder() {
        verifyEntriesInOrder(["drills", "games", "typing", "rewards", "statistics", "library"])
    }

    @MainActor
    func testRounds130To174HubEntriesOpenInOrder() {
        verifyEntriesInOrder(["forms", "grammar", "wordbooks", "statistics"])
    }

    @MainActor
    func testTradeWorkbenchEntryLoadingAndInteraction() {
        verifyEntriesInOrder(["tradeWorkbench"])
    }
}
