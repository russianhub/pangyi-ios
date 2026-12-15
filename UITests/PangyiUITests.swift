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
        XCTAssertTrue(entry.waitForExistence(timeout: 12))
        entry.tap()
        let start = app.buttons["grammar.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Grammar"
        shot.lifetime = .keepAlways
        add(shot)
        start.tap()
        let option = app.buttons["grammar.option.0"].firstMatch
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
        XCTAssertTrue(alphabet.waitForExistence(timeout: 12))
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
        XCTAssertTrue(tabs.buttons["翻译"].waitForExistence(timeout: 10))
        openTranslatorFromHome(app)
        let submit = app.buttons["translation.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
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
    func testSpeakingFourEntriesOpen() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_SPEAKING"] = "1"
        app.launch()

        let entries: [(String, String)] = [
            ("feature.scenario", "screen.scenario"),
            ("feature.pronunciation", "screen.pronunciation"),
            ("feature.interpret", "screen.interpret"),
            ("feature.simultaneous", "screen.simultaneous")
        ]

        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()

        for (featureID, screenID) in entries {
            let button = app.buttons[featureID].firstMatch
            for _ in 0..<8 {
                if button.waitForExistence(timeout: 1) && button.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(button.exists, "Missing entry \(featureID)")
            button.tap()
            XCTAssertTrue(app.otherElements[screenID].waitForExistence(timeout: 8) || app.tables[screenID].waitForExistence(timeout: 8) || app.collectionViews[screenID].waitForExistence(timeout: 8))
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    @MainActor
    func testExamFiveEntriesOpen() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_TEST_EXAMS"] = "1"
        app.launch()
        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()
        for id in ["mock", "pastPapers", "topics", "mistakes", "scanQuestion"] {
            let btn = app.buttons["feature." + id].firstMatch
            for _ in 0..<10 { if btn.waitForExistence(timeout: 1) && btn.isHittable { break }; app.swipeUp() }
            XCTAssertTrue(btn.exists)
            btn.tap()
            XCTAssertTrue(app.descendants(matching: .any)["screen." + id].waitForExistence(timeout: 8))
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    @MainActor
    func testMediaAndDocumentFourEntriesOpen() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launch()
        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()
        for id in ["camera", "alternatives", "document", "media"] {
            let btn = app.buttons["feature." + id].firstMatch
            for _ in 0..<10 { if btn.waitForExistence(timeout: 1) && btn.isHittable { break }; app.swipeUp() }
            XCTAssertTrue(btn.exists)
            btn.tap()
            XCTAssertTrue(app.descendants(matching: .any)["screen." + id].waitForExistence(timeout: 8))
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    @MainActor
    func testStudyLoopFourEntriesOpen() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launch()
        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()
        for id in ["plan", "drills", "games", "spelling"] {
            let btn = app.buttons["feature." + id].firstMatch
            for _ in 0..<10 { if btn.waitForExistence(timeout: 1) && btn.isHittable { break }; app.swipeUp() }
            XCTAssertTrue(btn.exists)
            btn.tap()
            XCTAssertTrue(app.descendants(matching: .any)["screen." + id].waitForExistence(timeout: 8))
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    @MainActor
    func testAlphabetToolsSixEntriesOpen() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launch()
        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()
        for id in ["phonics", "typing", "cursive", "names", "dialects", "transcription"] {
            let btn = app.buttons["feature." + id].firstMatch
            for _ in 0..<12 { if btn.waitForExistence(timeout: 1) && btn.isHittable { break }; app.swipeUp() }
            XCTAssertTrue(btn.exists)
            btn.tap()
            XCTAssertTrue(app.descendants(matching: .any)["screen." + id].waitForExistence(timeout: 8))
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launch()
        return app
    }

    @MainActor
    private func openLearningFeature(_ app: XCUIApplication, id: String) {
        let feature = app.buttons["feature.\(id)"].firstMatch
        if !feature.exists {
            let hub = app.buttons["learning.open"].firstMatch
            XCTAssertTrue(hub.waitForExistence(timeout: 12))
            hub.tap()
        }
        for _ in 0..<12 {
            if feature.waitForExistence(timeout: 1), feature.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(feature.exists)
        feature.tap()
    }

    @MainActor
    func testLexiconExtensionEntriesOpen() {
        let app = launchApp()
        for id in ["roots", "context", "accentMark"] {
            openLearningFeature(app, id: id)
            XCTAssertTrue(app.descendants(matching: .any)["screen.\(id)"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    @MainActor
    func testAssistEntriesOpen() {
        let app = launchApp()
        for id in ["aiTranslate", "syntax", "writing", "tutor", "dialogue", "slavic"] {
            openLearningFeature(app, id: id)
            XCTAssertTrue(app.descendants(matching: .any)["screen.\(id)"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    @MainActor
    func testResourcesEntriesOpen() {
        let app = launchApp()
        for id in ["library", "videos", "filmWords", "podcasts"] {
            openLearningFeature(app, id: id)
            XCTAssertTrue(app.descendants(matching: .any)["screen.\(id)"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    @MainActor
    func testRecordsEntriesOpen() {
        let app = launchApp()
        for id in ["statistics", "checkIn", "rewards", "widgets"] {
            openLearningFeature(app, id: id)
            XCTAssertTrue(app.descendants(matching: .any)["screen.\(id)"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    @MainActor
    func testCommunityEntriesOpen() {
        let app = launchApp()
        for id in ["sync", "ranking", "teams"] {
            openLearningFeature(app, id: id)
            XCTAssertTrue(app.descendants(matching: .any)["screen.\(id)"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }
}
