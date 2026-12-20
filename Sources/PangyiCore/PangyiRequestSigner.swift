import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Signs outbound API requests using `PY-HMAC-V1` (HKDF-SHA256 derived key + HMAC-SHA256)
/// to protect Pangyi backend endpoints against unauthorized scraping, cloning, and replay attacks.
///
/// Headers attached:
/// - `X-PY-Client`: `ios-v2`
/// - `X-PY-Timestamp`: Unix epoch seconds
/// - `X-PY-Nonce`: 32 lowercase hex characters (16 random bytes)
/// - `X-PY-Signature`: HMAC-SHA256(key, "METHOD\nPATHNAME\nTIMESTAMP\nNONCE\nSHA256_HEX(BODY)")
public enum PangyiRequestSigner {
    public static let clientHeader = "X-PY-Client"
    public static let timestampHeader = "X-PY-Timestamp"
    public static let nonceHeader = "X-PY-Nonce"
    public static let signatureHeader = "X-PY-Signature"
    public static let clientID = "ios-v2"

    private static let hkdfSalt = Data("py.api.hmac.v1.salt".utf8)
    private static let hkdfInfo = Data("com.pangyi.ios.api.hmac.v1".utf8)

    #if canImport(CryptoKit)
    internal static func deriveSigningKey(customSeed: Data? = nil) -> SymmetricKey {
        let seed = customSeed ?? PangyiVault.reconstructMasterSeed()
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: seed),
            salt: hkdfSalt,
            info: hkdfInfo,
            outputByteCount: 32
        )
    }

    public static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func computeSignature(
        method: String,
        pathname: String,
        timestamp: String,
        nonce: String,
        body: Data,
        customSeed: Data? = nil
    ) -> String {
        let bodyHash = sha256Hex(body)
        let canonical = "\(method.uppercased())\n\(pathname)\n\(timestamp)\n\(nonce)\n\(bodyHash)"
        let key = deriveSigningKey(customSeed: customSeed)
        let mac = HMAC<SHA256>.authenticationCode(for: Data(canonical.utf8), using: key)
        return mac.map { String(format: "%02x", $0) }.joined()
    }
    #endif

    public static func generateNonce() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        for i in 0..<bytes.count { bytes[i] = UInt8.random(in: 0...255) }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Attaches `PY-HMAC-V1` anti-scraping & anti-replay signature headers to `request`.
    public static func sign(_ request: inout URLRequest, now: Date = Date(), nonce: String? = nil) {
        #if canImport(CryptoKit)
        guard let url = request.url else { return }
        let method = (request.httpMethod ?? "GET").uppercased()
        let pathname = url.path.isEmpty ? "/" : url.path
        let ts = String(Int64(now.timeIntervalSince1970))
        let effectiveNonce = nonce ?? generateNonce()
        let body = request.httpBody ?? Data()
        let sig = computeSignature(
            method: method,
            pathname: pathname,
            timestamp: ts,
            nonce: effectiveNonce,
            body: body
        )
        request.setValue(clientID, forHTTPHeaderField: clientHeader)
        request.setValue(ts, forHTTPHeaderField: timestampHeader)
        request.setValue(effectiveNonce, forHTTPHeaderField: nonceHeader)
        request.setValue(sig, forHTTPHeaderField: signatureHeader)
        request.setValue(RuntimeIntegrityGuard.evaluate().headerValue, forHTTPHeaderField: RuntimeIntegrityGuard.integrityHeader)
        #endif
    }
}
