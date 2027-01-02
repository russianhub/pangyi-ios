import XCTest
@testable import PangyiCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class ServiceTests: XCTestCase {
    func testTranslationUsesExpectedEndpointAndDirection() async throws {
        let api = makeAPI()
        let result = try await TranslationService(api: api).translate("  Привет.  ", from: .russian)
        XCTAssertEqual(result.translation, "你好。")
    }

    func testConnectionProbeUsesEmptyRequestsAndChecksEachRoute() async throws {
        for route in APIClient.Route.allCases {
            let status = try await makeAPI(host: "probe").checkConnection(route)
            XCTAssertEqual(status, .reachable)
        }
    }

    func testConnectionProbeSeparatesTimeoutFromUnexpectedResponse() async throws {
        let timeout = try await makeAPI(host: "timeout").checkConnection(.translate)
        XCTAssertEqual(timeout, .timeout)
        let wrong = try await makeAPI(host: "wrongprobe").checkConnection(.lookup)
        XCTAssertEqual(wrong, .unexpectedHTTP(422))
        let unavailable = try await makeAPI(host: "unavailable").checkConnection(.translate)
        XCTAssertEqual(unavailable, .unexpectedHTTP(503))
    }

    func testDictionaryDecodesFormsAndStress() async throws {
        let entries = try await DictionaryService(api: makeAPI()).lookup("книгами")
        let word = try XCTUnwrap(entries.first)
        XCTAssertEqual(word.lemma, "книга")
        XCTAssertEqual(word.stress, "кни́га")
        XCTAssertEqual(word.forms?.first?.surface, "книгами")
        XCTAssertEqual(word.source?.revisionLink?.host, "ru.wiktionary.org")
        XCTAssertEqual(word.source?.licenseLink?.host, "creativecommons.org")
    }

    func testDictionaryStripsAcuteAccentsBeforeLookup() async throws {
        let entries = try await DictionaryService(api: makeAPI()).lookup("  кни\u{0301}гами  ")
        let word = try XCTUnwrap(entries.first)
        XCTAssertEqual(word.lemma, "книга")
    }

    func testDictionaryForwardsOptionalContext() async throws {
        let entries = try await DictionaryService(api: makeAPI())
            .lookup("стали", context: "Мы стали друзьями.")
        XCTAssertEqual(entries.first?.lemma, "стать")
    }

    func testNoEndpointAndInvalidInput() async {
        await expect(.unconfigured) {
            _ = try await TranslationService(api: APIClient(baseURL: nil)).translate("你好", from: .chinese)
        }
        await expect(.invalidInput) {
            _ = try await TranslationService(api: self.makeAPI()).translate("  ", from: .chinese)
        }
        await expect(.invalidInput) {
            _ = try await DictionaryService(api: self.makeAPI()).lookup(String(repeating: "я", count: 121))
        }
        XCTAssertFalse(APIClient(baseURL: URL(string: "http://test.invalid")).isConfigured)
        XCTAssertFalse(APIClient(baseURL: URL(string: "https://name:test@test.invalid")).isConfigured)
        do {
            _ = try await APIClient(baseURL: URL(string: "http://test.invalid")).loginAccount(identifier: "u", password: "secret")
            XCTFail("Expected loginAccount on http:// baseURL to fail closed")
        } catch let err as AuthAPIError {
            XCTAssertEqual(err, .service(.unconfigured))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        do {
            _ = try await APIClient(baseURL: URL(string: "https://name:test@test.invalid")).loginAccount(identifier: "u", password: "secret")
            XCTFail("Expected loginAccount on userInfo baseURL to fail closed")
        } catch let err as AuthAPIError {
            XCTAssertEqual(err, .service(.unconfigured))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testHTTPAndTransportErrors() async {
        let cases: [(String, ServiceError)] = [
            ("quota", .quota), ("unavailable", .unavailable), ("invalid", .invalidResponse),
            ("gateway", .timeout), ("edge", .timeout), ("request", .timeout),
            ("timeout", .timeout), ("offline", .offline), ("authorization", .authorization)
        ]
        for (host, expected) in cases {
            await expect(expected) {
                _ = try await TranslationService(api: self.makeAPI(host: host)).translate("你好", from: .chinese)
            }
        }
    }

    func testReviewIntervalsAndReset() {
        let now = Date(timeIntervalSince1970: 0)
        let first = ReviewState(dueAt: now).rated(remembered: true, at: now)
        XCTAssertEqual(first.streak, 1)
        XCTAssertEqual(first.dueAt.timeIntervalSince(now), 86_400)
        XCTAssertEqual(first.rated(remembered: true, at: now).dueAt.timeIntervalSince(now), 259_200)
        XCTAssertEqual(first.rated(remembered: false, at: now).streak, 0)
    }

    func testMakeSecureSessionConfigurationDisablesCacheCookiesAndCredentials() {
        let config = APIClient.makeSecureSessionConfiguration()
        XCTAssertNil(config.urlCache)
        XCTAssertNil(config.httpCookieStorage)
        XCTAssertNil(config.urlCredentialStorage)
        XCTAssertEqual(config.timeoutIntervalForRequest, 12)
        XCTAssertEqual(config.timeoutIntervalForResource, 30)
    }

    func testTranslationInputCheckHandlesEmptyValidAndTooLong() {
        XCTAssertEqual(TranslationInputCheck.evaluate("   \n "), .empty)
        XCTAssertEqual(
            TranslationInputCheck.evaluate("  Привет!  "),
            .valid(trimmed: "Привет!", scalarCount: 7)
        )
        let over = String(repeating: "я", count: 301)
        XCTAssertEqual(
            TranslationInputCheck.evaluate(over),
            .tooLong(scalarCount: 301, limit: 300)
        )
    }

    func testAnonymousDiagnosticsRecorderComputesPercentilesAndCapsCapacity() {
        let recorder = AnonymousDiagnosticsRecorder(capacity: 3)
        recorder.record(AnonymousRequestDiagnostic(route: "translate", durationMs: 120, httpStatus: 200))
        recorder.record(AnonymousRequestDiagnostic(route: "translate", durationMs: 400, httpStatus: 429, failureCategory: .quota))
        recorder.record(AnonymousRequestDiagnostic(route: "lookup", durationMs: 80, httpStatus: 200))
        recorder.record(AnonymousRequestDiagnostic(route: "translate", durationMs: 250, httpStatus: 200))

        XCTAssertEqual(recorder.snapshot().count, 3)
        XCTAssertEqual(recorder.snapshot().map(\.durationMs), [400, 80, 250])

        let summary = try? XCTUnwrap(DiagnosticLatencySummary.compute(samplesMs: [500, 100, 200, 300, 400]))
        XCTAssertEqual(summary?.count, 5)
        XCTAssertEqual(summary?.minMs, 100)
        XCTAssertEqual(summary?.medianMs, 300)
        XCTAssertEqual(summary?.p95Ms, 500)
        XCTAssertEqual(summary?.maxMs, 500)
    }

    func testDictionaryLookupSessionEvictsOldestAndRanksExactLemmaFirst() async throws {
        actor CallCounter {
            var count = 0
            func bump() -> Int { count += 1; return count }
        }
        let counter = CallCounter()
        let session = DictionaryLookupSession(maxEntries: 2) { query, _ in
            _ = await counter.bump()
            return [
                Lexeme(id: "other", lemma: "замокнуть", gloss: "淋湿"),
                Lexeme(id: "exact", lemma: query, gloss: "精确匹配")
            ]
        }

        let first = try await session.lookup("  Ёлка  ")
        XCTAssertEqual(first.first?.id, "exact")
        // Stress + ё/е + whitespace variant should hit session cache without refetch
        let cachedHit = try await session.lookup("е\u{0301}лка")
        XCTAssertEqual(cachedHit.first?.id, "exact")
        let callsAfterHit = await counter.count
        XCTAssertEqual(callsAfterHit, 1)

        _ = try await session.lookup("книга")
        _ = try await session.lookup("море")
        let countAfterEvict = await session.cachedCount
        XCTAssertEqual(countAfterEvict, 2)

        // Oldest ("елка") was evicted, "книга" and "море" remain cached
        _ = try await session.lookup("книга")
        let callsAfterKeptHit = await counter.count
        XCTAssertEqual(callsAfterKeptHit, 3)
    }

    func testServiceErrorUserMessagesAndRetryabilityCoverAllCases() {
        for err in ServiceError.allCases {
            XCTAssertFalse(err.userMessage(ru: false).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(err.userMessage(ru: true).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        XCTAssertTrue(ServiceError.timeout.isRetryable)
        XCTAssertTrue(ServiceError.offline.isRetryable)
        XCTAssertFalse(ServiceError.quota.isRetryable)
        XCTAssertFalse(ServiceError.invalidInput.isRetryable)
    }

    private func makeAPI(host: String = "fixture") -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FixtureProtocol.self]
        return APIClient(baseURL: URL(string: "https://\(host).invalid"), session: URLSession(configuration: config))
    }

    private func expect(_ expected: ServiceError, operation: () async throws -> Void) async {
        do {
            try await operation()
            XCTFail("Expected \(expected)")
        } catch {
            XCTAssertEqual(error as? ServiceError, expected)
        }
    }
}

private final class FixtureProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    private func requestBody() -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var body = Data()
        let bufferSize = 1024
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        while true {
            let count = stream.read(&buffer, maxLength: bufferSize)
            if count < 0 { return nil }
            if count == 0 { return body }
            body.append(contentsOf: buffer.prefix(count))
        }
    }

    override func startLoading() {
        guard let url = request.url, let host = url.host, let client else { return }
        if host == "timeout.invalid" || host == "offline.invalid" {
            let code: URLError.Code = host == "timeout.invalid" ? .timedOut : .notConnectedToInternet
            client.urlProtocol(self, didFailWithError: URLError(code))
            return
        }
        let status: Int
        let text: String
        switch (host, url.path) {
        case ("probe.invalid", "/v1/translate"), ("probe.invalid", "/v1/lookup"):
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(requestBody(), Data("{}".utf8))
            XCTAssertNil(url.query)
            status = 422
            text = url.path == "/v1/translate" ? #"{"error":"invalid_text"}"# : #"{"error":"invalid_query"}"#
        case ("wrongprobe.invalid", _): (status, text) = (422, #"{"error":"invalid_text"}"#)
        case ("gateway.invalid", _): (status, text) = (504, "{}")
        case ("edge.invalid", _): (status, text) = (524, "{}")
        case ("request.invalid", _): (status, text) = (408, "{}")
        case ("quota.invalid", _): (status, text) = (429, "{}")
        case ("unavailable.invalid", _): (status, text) = (503, "{}")
        case ("authorization.invalid", _): (status, text) = (401, "{}")
        case ("invalid.invalid", _): (status, text) = (200, "{}")
        case ("fixture.invalid", "/v1/translate"):
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            if let body = request.httpBody, let decoded = try? JSONSerialization.jsonObject(with: body) as? [String: String] {
                XCTAssertEqual(decoded, ["text": "Привет.", "source": "ru", "target": "zh-Hans"])
            }
            (status, text) = (200, #"{"translation":"你好。"}"#)
        case ("fixture.invalid", "/v1/lookup"):
            if let body = requestBody(),
               let decoded = try? JSONSerialization.jsonObject(with: body) as? [String: String],
               let q = decoded["query"] {
                XCTAssertFalse(q.unicodeScalars.contains("\u{0301}"))
                if q == "стали" {
                    XCTAssertEqual(decoded["context"], "Мы стали друзьями.")
                    (status, text) = (200, #"{"entries":[{"id":"stat","lemma":"стать","stress":"ста́ли","gloss":"стать"}]}"#)
                    break
                }
            }
            (status, text) = (200, #"{"entries":[{"id":"book","lemma":"книга","stress":"кни́га","gloss":"书","forms":[{"surface":"книгами","label":"工具格复数"}],"source":{"revisionURL":"https://ru.wiktionary.org/w/index.php?oldid=15077810","licenseURL":"https://creativecommons.org/licenses/by-sa/4.0/"}}]}"#)
        default:
            XCTFail("Unexpected request: \(url.path)")
            (status, text) = (404, "{}")
        }
        guard let response = HTTPURLResponse(url: url, statusCode: status,
                                             httpVersion: "HTTP/1.1", headerFields: nil) else { return }
        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client.urlProtocol(self, didLoad: Data(text.utf8))
        client.urlProtocolDidFinishLoading(self)
    }
}
