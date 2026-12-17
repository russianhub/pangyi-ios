import XCTest
@testable import PangyiCore

final class LexiconPackManifestTests: XCTestCase {
    private let validSHA = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

    func testManifestValidationEnforcesHTTPSAndSHA256AndAttribution() {
        let good = LexiconPackEntry(
            id: "ru-morph-opencorpora",
            titleZh: "OpenCorpora 俄语词形扩展包",
            titleRu: "Морфологический словарь OpenCorpora",
            version: 2,
            license: "CC BY-SA 3.0",
            licenseURL: "https://creativecommons.org/licenses/by-sa/3.0/",
            attribution: "OpenCorpora (https://opencorpora.org)",
            downloadURL: "https://example.org/packs/ru-morph-v2.json.gz",
            byteSize: 8_500_000,
            sha256: validSHA,
            entryCount: 120_000
        )
        let badHTTP = LexiconPackEntry(
            id: "insecure",
            titleZh: "不安全包",
            titleRu: "Insecure",
            version: 1,
            license: "CC BY-SA 4.0",
            licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
            attribution: "Wiktionary",
            downloadURL: "http://example.org/insecure.json",
            byteSize: 1000,
            sha256: validSHA,
            entryCount: 10
        )
        let badSHA = LexiconPackEntry(
            id: "bad-sha",
            titleZh: "坏校验包",
            titleRu: "Bad SHA",
            version: 1,
            license: "CC BY-SA 4.0",
            licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
            attribution: "Wiktionary",
            downloadURL: "https://example.org/bad.json",
            byteSize: 1000,
            sha256: "not-a-sha256",
            entryCount: 10
        )

        let manifest = LexiconPackManifest(schemaVersion: 1, updatedAt: "2026-12-17", packs: [good, badHTTP, badSHA])
        XCTAssertEqual(manifest.validatedPacks.map(\.id), ["ru-morph-opencorpora"])
        XCTAssertTrue(LexiconPackManifest.shouldUpdate(candidate: good, installedVersion: nil))
        XCTAssertTrue(LexiconPackManifest.shouldUpdate(candidate: good, installedVersion: 1))
        XCTAssertFalse(LexiconPackManifest.shouldUpdate(candidate: good, installedVersion: 2))
        XCTAssertFalse(LexiconPackManifest.shouldUpdate(candidate: badHTTP, installedVersion: nil))
    }

    func testExternalDictionaryLinksStripStressAndUseHTTPS() {
        let ruURL = ExternalDictionarySource.wiktionaryRu.url(for: "Приве́т")
        XCTAssertEqual(ruURL?.scheme, "https")
        XCTAssertEqual(ruURL?.host, "ru.wiktionary.org")
        XCTAssertTrue(ruURL?.absoluteString.contains("ru.wiktionary.org/wiki/") == true)
        XCTAssertFalse(ruURL?.absoluteString.contains("\u{0301}") == true)
        XCTAssertNil(ExternalDictionarySource.wiktionaryEn.url(for: "   "))
    }
}
