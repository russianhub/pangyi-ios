import Foundation
import XCTest
@testable import PangyiCore

final class BatchAReliabilityTests: XCTestCase {
    func testTranslationDiagnosticDistinguishesNetworkAndBackendFailures() {
        XCTAssertEqual(TranslationDiagnostic.classify(urlErrorCode: .cannotFindHost).category, .dns)
        XCTAssertEqual(TranslationDiagnostic.classify(urlErrorCode: .cannotConnectToHost).category, .connection)
        XCTAssertEqual(TranslationDiagnostic.classify(urlErrorCode: .serverCertificateUntrusted).category, .tls)
        XCTAssertEqual(TranslationDiagnostic.classify(urlErrorCode: .timedOut).category, .timeout)
        XCTAssertEqual(TranslationDiagnostic.classify(urlErrorCode: .notConnectedToInternet).category, .offline)

        let d1 = TranslationDiagnostic.classify(httpStatus: 503, serverErrorCode: "quota_store_unavailable")
        XCTAssertEqual(d1.category, .database)
        XCTAssertTrue(d1.isRetryable)

        let model = TranslationDiagnostic.classify(httpStatus: 502, serverErrorCode: "upstream_translation_failed")
        XCTAssertEqual(model.category, .model)
        XCTAssertTrue(model.isRetryable)

        let quota = TranslationDiagnostic.classify(httpStatus: 429, serverErrorCode: "quota_exceeded")
        XCTAssertEqual(quota.category, .quota)
        XCTAssertFalse(quota.isRetryable)

        let disabled = TranslationDiagnostic.classify(httpStatus: 429, serverErrorCode: "translate_disabled")
        XCTAssertEqual(disabled.category, .disabled)
        XCTAssertFalse(disabled.isRetryable)

        let api = TranslationDiagnostic.classify(httpStatus: 422, serverErrorCode: "invalid_text")
        XCTAssertEqual(api.category, .api)
        XCTAssertEqual(api.serviceError, .invalidInput)
    }

    func testMinimizeContextExtractsSingleContainingSentence() {
        let paragraph = "Вчера был дождь. Мы увидели старый замок на горе! Потом мы вернулись домой."
        let minimized = DictionaryService.minimizeContext(paragraph, around: "замок")
        XCTAssertEqual(minimized, "Мы увидели старый замок на горе!")

        let bounded = DictionaryService.minimizeContext(String(repeating: "а", count: 700), around: "а", maxScalars: 500)
        XCTAssertEqual(bounded?.unicodeScalars.count, 500)
    }

    func testPolysemousLexemeFavoritesDoNotCollide() {
        let store = StudyRepository(persistence: InMemoryStudyPersistence())
        let castle = Lexeme(id: "zamok_castle", lemma: "замок", stress: "за\u{0301}мок", gloss: "城堡")
        let lock = Lexeme(id: "zamok_lock", lemma: "замок", stress: "замо\u{0301}к", gloss: "门锁")

        let item1 = StudyItem.fromLexeme(castle)
        let item2 = StudyItem.fromLexeme(lock)
        XCTAssertNotEqual(item1.id, item2.id)

        XCTAssertTrue(store.toggleFavorite(item1))
        XCTAssertTrue(store.contains(id: item1.id))
        XCTAssertFalse(store.contains(id: item2.id))

        XCTAssertTrue(store.toggleFavorite(item2))
        XCTAssertEqual(store.allItems().count, 2)
    }

    func testDictionaryLookupSessionCoalescesConcurrentRequestsAndCachesInMemory() async throws {
        actor Counter {
            var count = 0
            func increment() -> Int {
                count += 1
                return count
            }
        }
        let counter = Counter()
        let session = DictionaryLookupSession { query, _ in
            _ = await counter.increment()
            try await Task.sleep(nanoseconds: 30_000_000)
            return [Lexeme(id: "lex-\(query)", lemma: query, stress: query, gloss: "释义")]
        }

        async let first = session.lookup("кни\u{0301}га", context: "Это книга.")
        async let second = session.lookup("КНИГА", context: "Это книга.")
        let (r1, r2) = try await (first, second)
        XCTAssertEqual(r1, r2)
        let callCountAfterConcurrent = await counter.count
        XCTAssertEqual(callCountAfterConcurrent, 1)

        // Subsequent call hits session memory cache without another fetch.
        let r3 = try await session.lookup("книга", context: "Это книга.")
        XCTAssertEqual(r3, r1)
        let callCountAfterCache = await counter.count
        XCTAssertEqual(callCountAfterCache, 1)

        await session.clearCache()
        let cachedAfterClear = await session.cachedCount
        XCTAssertEqual(cachedAfterClear, 0)
    }
}
