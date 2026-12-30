import Foundation
import XCTest
@testable import PangyiCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if os(macOS) && canImport(Security)
import Security
#endif

final class LocalWorkerE2ETests: XCTestCase {
    func testUnconfiguredLookupRejectsRequest() async {
        let unconfigured = APIClient(baseURL: nil)
        do {
            _ = try await DictionaryService(api: unconfigured).lookup("стали", context: "Мы стали друзьями.")
            XCTFail("Expected ServiceError.unconfigured")
        } catch {
            XCTAssertEqual(error as? ServiceError, .unconfigured)
        }
    }

    #if os(macOS) && canImport(Security)
    func testTranslationBothDirectionsAndQuota() async throws {
        try await withLocalWorker { baseURL, session in
            let service = TranslationService(api: APIClient(baseURL: baseURL, session: session))
            let russian = try await service.translate(" 你好 ", from: .chinese)
            XCTAssertEqual(russian.translation, "Привет")
            let chinese = try await service.translate("Спасибо", from: .russian)
            XCTAssertEqual(chinese.translation, "谢谢")
            do {
                _ = try await service.translate("你好", from: .chinese)
                XCTFail("Expected quota after two translations")
            } catch {
                XCTAssertEqual(error as? ServiceError, .quota)
            }
            let count = try await fetchRequestCount(baseURL: baseURL, session: session)
            XCTAssertEqual(count, 3)
        }
    }

    private func withLocalWorker(_ test: (URL, URLSession) async throws -> Void) async throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let scriptURL = packageRoot.appendingPathComponent("backend/scripts/local_e2e_server.mjs")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", scriptURL.path]

        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe
        try process.run()
        defer {
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
        }

        let readyLine = try readLine(from: stdoutPipe.fileHandleForReading)
        let readyPrefix = "READY https://127.0.0.1:"
        XCTAssertTrue(readyLine.hasPrefix(readyPrefix))
        let port = try XCTUnwrap(UInt16(readyLine.dropFirst(readyPrefix.count)))
        let baseURL = try XCTUnwrap(URL(string: "https://127.0.0.1:\(port)"))
        let certificateLine = try readLine(from: stdoutPipe.fileHandleForReading)
        XCTAssertTrue(certificateLine.hasPrefix("CERT "))
        let der = try XCTUnwrap(Data(base64Encoded: String(certificateLine.dropFirst("CERT ".count))))
        let certificate = try XCTUnwrap(SecCertificateCreateWithData(nil, der as CFData))

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config, delegate: LoopbackTrustDelegate(certificate: certificate),
                                 delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        try await test(baseURL, session)
    }

    func testEndToEndWordLookupAndDisambiguationAgainstLocalSQLiteWorker() async throws {
        try await withLocalWorker { baseURL, session in
            try await verifyLookups(baseURL: baseURL, session: session)
        }
    }

    private func verifyLookups(baseURL: URL, session: URLSession) async throws {
        // Verify the API counter before the first lookup.
        let statsBefore = try await fetchRequestCount(baseURL: baseURL, session: session)
        XCTAssertEqual(statsBefore, 0)

        let api = APIClient(baseURL: baseURL, session: session)
        let service = DictionaryService(api: api)

        // 2. 确认后上下文 1："Мы стали друзьями." -> 首选 стать
        let verbEntries = try await service.lookup("стали", context: "Мы стали друзьями.")
        XCTAssertEqual(verbEntries.count, 2)
        XCTAssertEqual(verbEntries.first?.lemma, "стать")
        XCTAssertEqual(verbEntries.first?.stress, "ста́ли")

        // 3. 确认后上下文 2："Нож сделан из стали." -> 首选 сталь
        let nounEntries = try await service.lookup("стали", context: "Нож сделан из стали.")
        XCTAssertEqual(nounEntries.count, 2)
        XCTAssertEqual(nounEntries.first?.lemma, "сталь")
        XCTAssertEqual(nounEntries.first?.stress, "ста́ли")

        // 4. 带重音符号查词："врачу́" -> 自动去重音命中 врач（与格单数）
        let accentedEntries = try await service.lookup("врачу\u{0301}", context: "Мне нужно записаться к врачу.")
        let vrachEntry = try XCTUnwrap(accentedEntries.first)
        XCTAssertEqual(vrachEntry.lemma, "врач")
        let dativeForm = try XCTUnwrap(vrachEntry.forms?.first { $0.surface == "врачу" })
        XCTAssertEqual(vrachEntry.stress, "врачу\u{0301}")
        XCTAssertEqual(dativeForm.label, "与格单数")
        XCTAssertEqual(vrachEntry.forms?.first?.label, "与格单数")

        let statsAfter = try await fetchRequestCount(baseURL: baseURL, session: session)
        XCTAssertEqual(statsAfter, 3)
    }

    private func fetchRequestCount(baseURL: URL, session: URLSession) async throws -> Int {
        let (data, response) = try await session.data(from: baseURL.appendingPathComponent("__stats"))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let decoded = try JSONDecoder().decode([String: Int].self, from: data)
        return decoded["apiRequestCount"] ?? -1
    }

    private func readLine(from handle: FileHandle) throws -> String {
        var buffer = Data()
        while buffer.count < 8192, let chunk = try handle.read(upToCount: 1), !chunk.isEmpty {
            if chunk.first == UInt8(ascii: "\n") {
                return String(decoding: buffer, as: UTF8.self)
            }
            buffer.append(chunk)
        }
        throw CocoaError(.fileReadCorruptFile)
    }
    #endif
}

#if os(macOS) && canImport(Security)
private final class LoopbackTrustDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let certificate: SecCertificate

    init(certificate: SecCertificate) {
        self.certificate = certificate
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.host == "127.0.0.1",
              challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        guard let trust = challenge.protectionSpace.serverTrust,
              SecTrustSetAnchorCertificates(trust, [certificate] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}
#endif
