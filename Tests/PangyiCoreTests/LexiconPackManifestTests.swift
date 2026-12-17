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

    func testDownloadedOpenPackIntegratesIntoOfflineLexiconIndex() throws {
        let packJSON = """
        {
          "schemaVersion": 1,
          "packId": "ru-wiktionary-core",
          "version": 1,
          "license": "CC BY-SA 4.0 / CC BY-SA 3.0",
          "licenseURL": "https://creativecommons.org/licenses/by-sa/4.0/",
          "attribution": "Wiktionary & UniMorph",
          "entryCount": 1,
          "entries": [
            {
              "id": "open-1-библиотека",
              "lemma": "библиотека",
              "stress": "библиоте́ка",
              "gloss": "noun · 图书馆",
              "forms": [
                { "surface": "библиоте́ки", "label": "N;INAN;FEM;SG;GEN" }
              ],
              "examples": [
                "Я работаю в библиотеке.\\n我在图书馆工作。"
              ]
            }
          ]
        }
        """
        let pack = try DownloadedLexiconPackPayload.decode(from: Data(packJSON.utf8))
        XCTAssertEqual(pack.packId, "ru-wiktionary-core")
        let index = OfflineLexiconIndex(extraPacks: [pack])
        XCTAssertTrue(index.search("библиотеки").contains { $0.lemma == "библиотека" })
        XCTAssertTrue(index.search("图书馆").contains { $0.lemma == "библиотека" })
    }

    func testLexiconPackStoreInstallsVerifiesSHA256AndProtectsAgainstTampering() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pangyi-pack-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LexiconPackStore(directoryURL: tempDir)
        let rawJSON = """
        {"schemaVersion":1,"packId":"ru-test-pack","version":1,"license":"CC BY-SA 4.0","licenseURL":"https://creativecommons.org/licenses/by-sa/4.0/","attribution":"Wiktionary","entryCount":1,"entries":[{"id":"p1","lemma":"окно","stress":"окно́","gloss":"名词 · 窗户"}]}
        """
        let data = Data(rawJSON.utf8)
        let digest = LexiconPackStore.sha256Hex(of: data) ?? validSHA
        let entry = LexiconPackEntry(
            id: "ru-test-pack",
            titleZh: "测试词库包",
            titleRu: "Тестовый пакет",
            version: 1,
            license: "CC BY-SA 4.0",
            licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
            attribution: "Wiktionary",
            downloadURL: "https://example.org/ru-test-pack.json",
            byteSize: Int64(data.count),
            sha256: digest,
            entryCount: 1
        )

        let installed = try store.install(data: data, manifestEntry: entry)
        XCTAssertEqual(installed.packId, "ru-test-pack")
        XCTAssertEqual(store.loadAllInstalledPacks().count, 1)

        // Tampered payload with mismatched SHA256 must be rejected without deleting existing valid pack
        let tampered = Data(rawJSON.replacingOccurrences(of: "窗户", with: "大门").utf8)
        XCTAssertThrowsError(try store.install(data: tampered, manifestEntry: entry))
        XCTAssertEqual(store.loadAllInstalledPacks().first?.entries.first?.gloss, "名词 · 窗户")

        store.removePack(id: "ru-test-pack")
        XCTAssertTrue(store.loadAllInstalledPacks().isEmpty)
    }
}
