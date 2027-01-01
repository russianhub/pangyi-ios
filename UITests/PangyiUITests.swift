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
        for _ in 0..<5 {
            if alphabet.waitForExistence(timeout: 3) && isTappableRow(alphabet, in: app) { break }
            dragList(app, up: true)
        }
        XCTAssertTrue(alphabet.waitForExistence(timeout: 8) && alphabet.isHittable, "quick.alphabet should be visible and hittable")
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
        _ = app.navigationBars["全部功能"].waitForExistence(timeout: 6)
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
                let backBtn = app.navigationBars.buttons.firstMatch
                XCTAssertTrue(backBtn.waitForExistence(timeout: 4))
                backBtn.tap()
                XCTAssertTrue(app.navigationBars["全部功能"].waitForExistence(timeout: 6), "Should return to hub after \(id)")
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
        let app = launchHubWithFixtures()
        openLearningFeature(app, id: "tradeWorkbench")

        // 1. Entry & offline dataset loaded
        let screen = app.descendants(matching: .any)["screen.tradeWorkbench"].firstMatch
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "TradeWorkbench screen should appear")
        let banner = app.descendants(matching: .any)["trade.privacyBanner"].firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 6), "Privacy guardrail banner should be visible")
        let termCount = app.staticTexts["trade.termCount"].firstMatch
        XCTAssertTrue(termCount.waitForExistence(timeout: 6), "Offline terms count should load")
        XCTAssertTrue(termCount.label.contains("84"), "Expected 84 offline terms, got: \(termCount.label)")

        // 2. Search filtering + category filtering
        let searchField = app.textFields["trade.searchField"].firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 6))
        searchField.tap()
        searchField.typeText("FOB")
        let fobTerm = app.descendants(matching: .any)["trade.term.term_003"].firstMatch
        XCTAssertTrue(fobTerm.waitForExistence(timeout: 6), "FOB term should match search")
        XCTAssertFalse(termCount.label.contains("84"), "Search should narrow term count")

        // Clear search
        searchField.tap()
        if let value = searchField.value as? String, !value.isEmpty {
            let deletes = String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count)
            searchField.typeText(deletes)
        }

        let customsChip = app.buttons["trade.termCategory.customs"].firstMatch
        XCTAssertTrue(customsChip.waitForExistence(timeout: 6))
        customsChip.tap()
        XCTAssertFalse(termCount.label.contains("84"), "Category filter should narrow term count")
        let allChip = app.buttons["trade.termCategory.all"].firstMatch
        XCTAssertTrue(allChip.waitForExistence(timeout: 6))
        allChip.tap()
        XCTAssertTrue(app.descendants(matching: .any)["trade.term.term_001"].firstMatch.waitForExistence(timeout: 6))

        // 3. TTS, Copy + toast, and Lookup navigation
        let speakTerm = app.buttons["trade.term.speak.term_001"].firstMatch
        if !speakTerm.isHittable { dragList(app, up: true) }
        XCTAssertTrue(speakTerm.waitForExistence(timeout: 6))
        speakTerm.tap()

        let copyTerm = app.buttons["trade.term.copy.term_001"].firstMatch
        XCTAssertTrue(copyTerm.waitForExistence(timeout: 6))
        copyTerm.tap()
        XCTAssertTrue(app.staticTexts["trade.copiedHint"].firstMatch.waitForExistence(timeout: 4), "Copy toast should appear")

        let lookupTerm = app.buttons["trade.term.lookup.term_001"].firstMatch
        XCTAssertTrue(lookupTerm.waitForExistence(timeout: 6))
        lookupTerm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["screen.lookup"].firstMatch.waitForExistence(timeout: 8), "Word lookup should open")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(screen.waitForExistence(timeout: 8))

        // 4. Tab switch -> 模板填空: select template, fill placeholders, verify rendered output
        let tabPicker = app.segmentedControls["trade.tabPicker"].firstMatch
        XCTAssertTrue(tabPicker.waitForExistence(timeout: 6))
        tabPicker.buttons.element(boundBy: 1).tap()

        let outreachChip = app.buttons["trade.templateCategory.outreach"].firstMatch
        XCTAssertTrue(outreachChip.waitForExistence(timeout: 6))
        outreachChip.tap()

        let tpl001 = app.buttons["trade.template.tpl_001"].firstMatch
        XCTAssertTrue(tpl001.waitForExistence(timeout: 6))
        tpl001.tap()

        let companyField = app.textFields["trade.placeholder.company"].firstMatch
        XCTAssertTrue(companyField.waitForExistence(timeout: 6))
        companyField.tap()
        companyField.typeText("PangyiTrade")

        let productField = app.textFields["trade.placeholder.product"].firstMatch
        XCTAssertTrue(productField.waitForExistence(timeout: 6))
        productField.tap()
        productField.typeText("CNC parts")

        let previewRu = app.staticTexts["trade.preview.ru"].firstMatch
        XCTAssertTrue(previewRu.waitForExistence(timeout: 6))
        XCTAssertTrue(previewRu.label.contains("PangyiTrade"), "Rendered RU should include company placeholder")
        XCTAssertTrue(previewRu.label.contains("CNC parts"), "Rendered RU should include product placeholder")

        let previewZh = app.staticTexts["trade.preview.zh"].firstMatch
        XCTAssertTrue(previewZh.waitForExistence(timeout: 6))
        XCTAssertTrue(previewZh.label.contains("PangyiTrade"), "Rendered ZH should include company placeholder")

        // 5. Template TTS, Copy, Private Translate Cancel & Confirm
        let speakTpl = app.buttons["trade.template.speak"].firstMatch
        if !speakTpl.isHittable { app.swipeUp() }
        XCTAssertTrue(speakTpl.waitForExistence(timeout: 6))
        speakTpl.tap()

        let copyTpl = app.buttons["trade.template.copy"].firstMatch
        XCTAssertTrue(copyTpl.waitForExistence(timeout: 6))
        copyTpl.tap()
        XCTAssertTrue(app.staticTexts["trade.copiedHint"].firstMatch.waitForExistence(timeout: 4))

        let privateBtn = app.buttons["trade.template.privateTranslate"].firstMatch
        XCTAssertTrue(privateBtn.waitForExistence(timeout: 6))
        privateBtn.tap()

        let cancelAlertBtn = app.alerts.buttons["取消"].firstMatch
        XCTAssertTrue(cancelAlertBtn.waitForExistence(timeout: 5), "Private translate confirm alert should appear")
        cancelAlertBtn.tap()
        XCTAssertTrue(screen.exists, "Canceling private translate should keep user on TradeWorkbench")

        privateBtn.tap()
        let confirmAlertBtn = app.alerts.buttons["确认发送"].firstMatch
        XCTAssertTrue(confirmAlertBtn.waitForExistence(timeout: 5))
        confirmAlertBtn.tap()
        XCTAssertTrue(app.descendants(matching: .any)["screen.translate"].firstMatch.waitForExistence(timeout: 8), "Confirming private translate should open translator")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(screen.waitForExistence(timeout: 8))

        // 6. Tab switch -> 风险核对: detect offline risk clauses
        tabPicker.buttons.element(boundBy: 2).tap()
        let riskInput = app.textViews["trade.risk.input"].firstMatch
        XCTAssertTrue(riskInput.waitForExistence(timeout: 6))
        riskInput.tap()
        riskInput.typeText("договором предусмотрена пеня и 100% постоплата")

        let riskCount = app.staticTexts["trade.risk.count"].firstMatch
        XCTAssertTrue(riskCount.waitForExistence(timeout: 6))
        XCTAssertTrue(riskCount.label.contains("2"), "Expected 2 risk hits, got: \(riskCount.label)")
        XCTAssertTrue(app.descendants(matching: .any)["trade.risk.hit.risk_001"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(app.descendants(matching: .any)["trade.risk.hit.risk_002"].firstMatch.waitForExistence(timeout: 6))
    }

    @MainActor
    func testTradeWorkbenchOfflineLoadFailureAndRetry() {
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_UI_TEST_TRADE_FAIL_ONCE"] = "1"
        app.launch()

        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()

        openLearningFeature(app, id: "tradeWorkbench")
        let retryBtn = app.buttons["trade.retryButton"].firstMatch
        XCTAssertTrue(retryBtn.waitForExistence(timeout: 8), "Retry button should appear on offline pack load error")
        retryBtn.tap()

        let banner = app.descendants(matching: .any)["trade.privacyBanner"].firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 8), "Retry should recover and load offline dataset")
        XCTAssertTrue(app.descendants(matching: .any)["trade.term.term_001"].firstMatch.waitForExistence(timeout: 6))
    }

    @MainActor
    func testQ09_15MuseumGuideFavoriteCloseHall2SkipAndRestartRestore() {
        let suiteName = "pangyi.uitest.museum.\(UUID().uuidString)"
        let app = XCUIApplication()
        app.launchEnvironment["PANGYI_UI_TEST_MODE"] = "1"
        app.launchEnvironment["PANGYI_UI_TEST_MUSEUM_SUITE"] = suiteName
        app.launchEnvironment["PANGYI_UI_TEST_RESET_MUSEUM"] = "1"
        app.launch()

        let hub = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()

        openLearningFeature(app, id: "museumGuide")

        // 1. Starts on Hall 1 with exact full title
        let currentTitle = app.staticTexts["museum.currentHallTitle"].firstMatch
        XCTAssertTrue(currentTitle.waitForExistence(timeout: 8))
        XCTAssertEqual(currentTitle.label, "第一厅 · 古代陶器")

        // 2. Favorite Hall 1 exhibit, navigate to Hall 2, assert exact full title
        let fav1 = app.buttons["museum.fav.ex-1-1"].firstMatch
        if !fav1.isHittable { app.swipeUp() }
        XCTAssertTrue(fav1.waitForExistence(timeout: 6))
        fav1.tap()

        let nextHall = app.buttons["museum.nextHall"].firstMatch
        if !nextHall.isHittable { app.swipeDown() }
        XCTAssertTrue(nextHall.waitForExistence(timeout: 6))
        nextHall.tap()
        XCTAssertEqual(currentTitle.label, "第二厅 · 冬日油画")

        // 3. Favorite Hall 2 exhibit
        let fav2 = app.buttons["museum.fav.ex-2-1"].firstMatch
        if !fav2.isHittable { app.swipeUp() }
        XCTAssertTrue(fav2.waitForExistence(timeout: 6))
        fav2.tap()

        // 4. Close Hall 2 -> falls back to Hall 1, then Next Hall skips Hall 2 to Hall 3
        let closeHall2 = app.buttons["museum.toggleClose.hall-2"].firstMatch
        if !closeHall2.isHittable { app.swipeDown() }
        XCTAssertTrue(closeHall2.waitForExistence(timeout: 6))
        closeHall2.tap()
        XCTAssertEqual(currentTitle.label, "第一厅 · 古代陶器")

        nextHall.tap()
        XCTAssertEqual(currentTitle.label, "第三厅 · 传统乐器")

        // 5. Switch to Favorites tab -> verify order, original full hall titles & Russian label
        let tabPicker = app.segmentedControls["museum.tabPicker"].firstMatch
        XCTAssertTrue(tabPicker.waitForExistence(timeout: 6))
        tabPicker.buttons.element(boundBy: 1).tap()

        let card1 = app.descendants(matching: .any)["museum.favoriteCard.ex-1-1"].firstMatch
        let card2 = app.descendants(matching: .any)["museum.favoriteCard.ex-2-1"].firstMatch
        XCTAssertTrue(card1.waitForExistence(timeout: 6))
        XCTAssertTrue(card2.waitForExistence(timeout: 6))
        XCTAssertLessThan(card1.frame.minY, card2.frame.minY, "Favorites must preserve exact favorite order")

        let hdr1 = app.staticTexts["museum.favoriteHeader.ex-1-1"].firstMatch
        let hdr2 = app.staticTexts["museum.favoriteHeader.ex-2-1"].firstMatch
        let ru2 = app.staticTexts["museum.favoriteRu.ex-2-1"].firstMatch
        XCTAssertEqual(hdr1.label, "#1 · 第一厅 · 古代陶器")
        XCTAssertEqual(hdr2.label, "#2 · 第二厅 · 冬日油画")
        XCTAssertEqual(ru2.label, "У́тренний тума́н над замёрзшим бе́регом ре́ки. Холст, ма́сло.")

        // 6. Terminate and relaunch WITHOUT reset -> verify closed Hall 2, Hall 3 position & ordered favorites restore
        app.terminate()
        app.launchEnvironment.removeValue(forKey: "PANGYI_UI_TEST_RESET_MUSEUM")
        app.launch()

        let hubAfter = app.buttons["learning.open"].firstMatch
        XCTAssertTrue(hubAfter.waitForExistence(timeout: 12))
        hubAfter.tap()
        openLearningFeature(app, id: "museumGuide")

        let restoredTitle = app.staticTexts["museum.currentHallTitle"].firstMatch
        XCTAssertTrue(restoredTitle.waitForExistence(timeout: 8))
        XCTAssertEqual(restoredTitle.label, "第三厅 · 传统乐器")

        let tabPickerAfter = app.segmentedControls["museum.tabPicker"].firstMatch
        XCTAssertTrue(tabPickerAfter.waitForExistence(timeout: 6))
        tabPickerAfter.buttons.element(boundBy: 1).tap()

        XCTAssertEqual(app.staticTexts["museum.favoriteHeader.ex-1-1"].firstMatch.label, "#1 · 第一厅 · 古代陶器")
        XCTAssertEqual(app.staticTexts["museum.favoriteHeader.ex-2-1"].firstMatch.label, "#2 · 第二厅 · 冬日油画")
        XCTAssertEqual(app.staticTexts["museum.favoriteRu.ex-2-1"].firstMatch.label, "У́тренний тума́н над замёрзшим бе́регом ре́ки. Холст, ма́сло.")
    }
}
