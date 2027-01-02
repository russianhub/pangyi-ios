import Foundation
import Testing
@testable import PangyiCore

@Suite("QuickLookupEngineStore & RussianMnemonicEngine")
struct QuickLookupEngineStoreTests {

    @Test("Default dock exposes exactly 6 flagship cards with settings pinned at slot 6")
    func defaultDockHasSixFlagshipCards() {
        let dock = QuickLookupEngineStore.dockTools(from: QuickLookupEngineStore.defaultTools)
        #expect(dock.count == 6)
        #expect(dock[0].kind == .mnemonic)
        #expect(dock[1].kind == .morphology)
        #expect(dock[2].id == "builtin.bkrs")
        #expect(dock[3].id == "builtin.qianyi")
        #expect(dock[4].id == "builtin.deepl")
        #expect(dock[5].kind == .settings)
    }

    @Test("DeepL URL auto-switches between RU->ZH and ZH->RU and strips stress marks")
    func deepLAutoDirectionAndStressStripping() {
        let deepl = QuickLookupEngineStore.defaultTools.first(where: { $0.id == "builtin.deepl" })!

        let ruURL = QuickLookupEngineStore.resolvedURL(for: deepl, query: "праба\u{0301}бка")
        #expect(ruURL != nil)
        #expect(ruURL!.absoluteString.contains("#ru/zh-hans/"))
        #expect(!ruURL!.absoluteString.contains("%CC%81"))

        let zhURL = QuickLookupEngineStore.resolvedURL(for: deepl, query: "曾祖母")
        #expect(zhURL != nil)
        #expect(zhURL!.absoluteString.contains("#zh/ru/"))

        let emptyURL = QuickLookupEngineStore.resolvedURL(for: deepl, query: "   ")
        #expect(emptyURL?.absoluteString == "https://www.deepl.com/translator")
    }

    @Test("BKRS and custom web tools resolve URLs cleanly")
    func bkrsAndCustomToolsResolve() {
        let bkrs = QuickLookupEngineStore.defaultTools.first(where: { $0.id == "builtin.bkrs" })!
        let url = QuickLookupEngineStore.resolvedURL(for: bkrs, query: "политический")
        #expect(url?.host == "bkrs.info")

        let custom = QuickLookupEngineStore.makeCustomWebTool(
            title: "OpenCorpora",
            urlTemplate: "opencorpora.org/dict.php?act=lemma&word={word}",
            palette: .emerald
        )
        #expect(custom.urlTemplate?.hasPrefix("https://") == true)
        #expect(custom.isBuiltIn == false)
        let customURL = QuickLookupEngineStore.resolvedURL(for: custom, query: "дом")
        #expect(customURL?.host == "opencorpora.org")

        #expect(QuickLookupEngineStore.isValidCustomURLTemplate("opencorpora.org/dict.php?word={word}"))
        #expect(QuickLookupEngineStore.isValidCustomURLTemplate("https://bkrs.info/slovo.php?ch={word}"))
        #expect(!QuickLookupEngineStore.isValidCustomURLTemplate("javascript:alert(1)"))
        #expect(!QuickLookupEngineStore.isValidCustomURLTemplate("file:///etc/passwd"))
        #expect(!QuickLookupEngineStore.isValidCustomURLTemplate("data:text/html,<h1>hi</h1>"))
        #expect(!QuickLookupEngineStore.isValidCustomURLTemplate("not a url"))
        #expect(!QuickLookupEngineStore.isValidCustomURLTemplate("https://bkrs.info@evil.com/q={word}"))
        #expect(!QuickLookupEngineStore.isValidCustomURLTemplate("https://user:pass@bkrs.info/q={word}"))

        let malicious = QuickLookupEngineStore.makeCustomWebTool(
            title: "Evil",
            urlTemplate: "javascript:alert({word})"
        )
        #expect(QuickLookupEngineStore.resolvedURL(for: malicious, query: "дом") == nil)
        #expect(QuickLookupEngineStore.resolvedURL(for: malicious, query: "") == nil)

        let spoofed = QuickLookupEngineStore.makeCustomWebTool(
            title: "Spoof",
            urlTemplate: "https://bkrs.info@evil.com/q={word}"
        )
        #expect(QuickLookupEngineStore.resolvedURL(for: spoofed, query: "дом") == nil)
        #expect(bkrs.subtitle(ru: true).contains("словарь"))
        #expect(custom.subtitle(ru: true) == custom.subtitleZh)
    }

    @Test("UserDefaults persistence saves, loads, and resets custom engines")
    func persistenceSaveLoadReset() {
        let suiteName = "pangyi.tests.quicklookup.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var tools = QuickLookupEngineStore.defaultTools
        let custom = QuickLookupEngineStore.makeCustomWebTool(
            title: "测试词典",
            urlTemplate: "https://example.com/q={word}"
        )
        tools.insert(custom, at: 0)
        QuickLookupEngineStore.save(tools, to: defaults)

        let loaded = QuickLookupEngineStore.load(from: defaults)
        #expect(loaded.first?.titleZh == "测试词典")
        #expect(QuickLookupEngineStore.dockTools(from: loaded).count == 6)

        let resetTools = QuickLookupEngineStore.reset(in: defaults)
        #expect(resetTools.first?.id == "builtin.mnemonic")
    }

    @Test("RussianMnemonicEngine dissects прабабка and политический into meaningful morphemes")
    func mnemonicDissectsRussianWords() {
        let prababka = RussianMnemonicEngine.analyze(word: "праба\u{0301}бка", gloss: "曾祖母；外曾祖母")
        #expect(prababka.word == "прабабка")
        #expect(prababka.pieces.contains(where: { $0.kind == .prefix && $0.text == "пра-" }))
        #expect(prababka.pieces.contains(where: { $0.kind == .root }))
        #expect(prababka.memoryHook.contains("пра-"))
        #expect(prababka.copyableSummary.contains("旁译俄语"))
        #expect(MorphemePiece.Kind.prefix.label(ru: true) == "Приставка")
        #expect(MorphemePiece.Kind.root.label(ru: true) == "Корень")
        #expect(MorphemePiece.Kind.suffix.label(ru: true) == "Суффикс")
        #expect(MorphemePiece.Kind.ending.label(ru: true) == "Окончание")

        let polit = RussianMnemonicEngine.analyze(word: "политический", gloss: "政治的；政治上的")
        #expect(polit.pieces.contains(where: { $0.kind == .suffix && $0.text == "-ическ-" }))
        #expect(polit.pieces.contains(where: { $0.kind == .ending && $0.text == "-ий" }))
    }
}
