import Foundation
import Testing
@testable import PangyiCore

#if canImport(CryptoKit)
@Suite("PangyiRequestSigner PY-HMAC-V1 Tests")
struct APISignatureTests {

    @Test("Cross-platform HMAC-SHA256 matches Cloudflare Worker security_guard.mjs byte-for-byte")
    func crossPlatformWorkerVector() {
        let sig = PangyiRequestSigner.computeSignature(
            method: "POST",
            pathname: "/v1/arena/register",
            timestamp: "1766201600",
            nonce: "0123456789abcdef0123456789abcdef",
            body: Data("{\"username\":\"pangyi_vip\"}".utf8)
        )
        #expect(sig == "765ed66932163d494381fa428b85f688d4b8ae885bdf983d36a37e7b15725153")
    }

    @Test("Signing a URLRequest attaches all four PY-HMAC-V1 headers and detects body mutation")
    func signURLRequestHeaders() throws {
        let url = try #require(URL(string: "https://pangyi-ios-api.knm376870.workers.dev/v1/arena/register"))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data("{\"username\":\"pangyi_vip\"}".utf8)

        let fixedDate = Date(timeIntervalSince1970: 1766201600)
        PangyiRequestSigner.sign(&request, now: fixedDate, nonce: "0123456789abcdef0123456789abcdef")

        #expect(request.value(forHTTPHeaderField: PangyiRequestSigner.clientHeader) == "ios-v2")
        #expect(request.value(forHTTPHeaderField: PangyiRequestSigner.timestampHeader) == "1766201600")
        #expect(request.value(forHTTPHeaderField: PangyiRequestSigner.nonceHeader) == "0123456789abcdef0123456789abcdef")
        #expect(
            request.value(forHTTPHeaderField: PangyiRequestSigner.signatureHeader)
                == "765ed66932163d494381fa428b85f688d4b8ae885bdf983d36a37e7b15725153"
        )

        let tamperedSig = PangyiRequestSigner.computeSignature(
            method: "POST",
            pathname: "/v1/arena/register",
            timestamp: "1766201600",
            nonce: "0123456789abcdef0123456789abcdef",
            body: Data("{\"username\":\"attacker\"}".utf8)
        )
        #expect(tamperedSig != request.value(forHTTPHeaderField: PangyiRequestSigner.signatureHeader))
    }
}
#endif
