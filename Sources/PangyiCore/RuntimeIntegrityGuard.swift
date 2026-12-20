import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(Security)
import Security
#endif
#if canImport(Darwin)
import Darwin
import MachO
#endif
#if canImport(DeviceCheck) && os(iOS)
import DeviceCheck
#endif

/// Runtime environment & anti-tampering report for Pangyi iOS.
public struct RuntimeIntegrityReport: Equatable, Sendable {
    public enum EnvironmentKind: String, Equatable, Sendable {
        case productionDevice = "prod"
        case simulator = "sim"
        case debugBuild = "debug"
        case uiTest = "uitest"
    }

    public let environment: EnvironmentKind
    public let isDebuggerAttached: Bool
    public let injectedLibraries: [String]
    public let bundleIDValid: Bool
    public let isVaultActive: Bool
    public let isAppAttestSupported: Bool

    /// Only flags tampering on real Release physical iOS devices (never triggers false positives
    /// in DEBUG builds, Xcode Simulators, or automated UI/unit tests).
    public var isTampered: Bool {
        guard environment == .productionDevice else { return false }
        return isDebuggerAttached || !injectedLibraries.isEmpty || !bundleIDValid
    }

    /// Compact telemetry header attached to outbound API requests (`X-PY-Integrity`).
    public var headerValue: String {
        let state = isTampered ? "flagged" : "clean"
        let attest = isAppAttestSupported ? "yes" : "no"
        let vault = isVaultActive ? "on" : "off"
        return "v=1;env=\(environment.rawValue);state=\(state);attest=\(attest);vault=\(vault)"
    }

    public init(
        environment: EnvironmentKind,
        isDebuggerAttached: Bool,
        injectedLibraries: [String],
        bundleIDValid: Bool,
        isVaultActive: Bool,
        isAppAttestSupported: Bool
    ) {
        self.environment = environment
        self.isDebuggerAttached = isDebuggerAttached
        self.injectedLibraries = injectedLibraries
        self.bundleIDValid = bundleIDValid
        self.isVaultActive = isVaultActive
        self.isAppAttestSupported = isAppAttestSupported
    }
}

/// Evaluates runtime integrity: debugger attachment (`P_TRACED`), Mach-O dyld injection scan,
/// bundle identifier verification, and Apple App Attest hardware capability.
public enum RuntimeIntegrityGuard {
    public static let integrityHeader = "X-PY-Integrity"

    /// Known dynamic instrumentation / reverse-engineering library substrings (lowercased).
    public static let suspiciousDylibMarkers: [String] = [
        "fridagadget",
        "frida-agent",
        "frida-server",
        "cydiasubstrate",
        "substrateloader",
        "libhooker",
        "ellekit",
        "cycript",
        "sslkillswitch",
        "shadow.dylib"
    ]

    public static let allowedBundlePrefixes: [String] = [
        "com.russianhub.pangyi",
        "com.pangyi."
    ]

    public static func currentEnvironment() -> RuntimeIntegrityReport.EnvironmentKind {
        if ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] == "1" {
            return .uiTest
        }
        #if targetEnvironment(simulator)
        return .simulator
        #elseif DEBUG
        return .debugBuild
        #else
        return .productionDevice
        #endif
    }

    /// Pure-function scanner exposed for deterministic unit testing.
    public static func detectSuspiciousLibraries(in imagePaths: [String]) -> [String] {
        var hits: [String] = []
        for path in imagePaths {
            let lower = path.lowercased()
            if suspiciousDylibMarkers.contains(where: { lower.contains($0) }) {
                hits.append(URL(fileURLWithPath: path).lastPathComponent)
            }
        }
        return Array(Set(hits)).sorted()
    }

    public static func isBundleIdentifierAllowed(_ bundleID: String?) -> Bool {
        guard let bundleID, !bundleID.isEmpty else { return false }
        return allowedBundlePrefixes.contains { bundleID.hasPrefix($0) }
    }

    public static func isDebuggerCurrentlyAttached() -> Bool {
        #if canImport(Darwin)
        var info = kinfo_proc()
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        var size = MemoryLayout<kinfo_proc>.stride
        let result = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        guard result == 0 else { return false }
        return (info.kp_proc.p_flag & P_TRACED) != 0
        #else
        return false
        #endif
    }

    public static func loadedImagePaths() -> [String] {
        #if canImport(Darwin)
        let count = _dyld_image_count()
        var paths: [String] = []
        paths.reserveCapacity(Int(count))
        for idx in 0..<count {
            if let cName = _dyld_get_image_name(idx) {
                paths.append(String(cString: cName))
            }
        }
        return paths
        #else
        return []
        #endif
    }

    public static func isAppAttestAvailable() -> Bool {
        #if canImport(DeviceCheck) && os(iOS)
        if #available(iOS 14.0, *) {
            return DCAppAttestService.shared.isSupported
        }
        return false
        #else
        return false
        #endif
    }

    public static func evaluate() -> RuntimeIntegrityReport {
        let env = currentEnvironment()
        let debugger = (env == .productionDevice) ? isDebuggerCurrentlyAttached() : false
        let injected = detectSuspiciousLibraries(in: loadedImagePaths())
        let bundleOK = (env == .productionDevice)
            ? isBundleIdentifierAllowed(Bundle.main.bundleIdentifier)
            : true
        return RuntimeIntegrityReport(
            environment: env,
            isDebuggerAttached: debugger,
            injectedLibraries: injected,
            bundleIDValid: bundleOK,
            isVaultActive: OfflineVaultStore.shared.isEncryptedVaultActive,
            isAppAttestSupported: isAppAttestAvailable()
        )
    }
}

/// Hardware-bound device-only Keychain storage (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`)
/// for sensitive credentials such as App Attest Key IDs and session secrets.
public enum PangyiKeychainStore {
    private static let defaultService = "com.russianhub.pangyi.ios.secure"

    @discardableResult
    public static func save(_ value: String, account: String, service: String = defaultService) -> Bool {
        #if canImport(Security)
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var attrs = query
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attrs as CFDictionary, nil) == errSecSuccess
        #else
        return false
        #endif
    }

    public static func load(account: String, service: String = defaultService) -> String? {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
        #else
        return nil
        #endif
    }

    public static func delete(account: String, service: String = defaultService) {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        #endif
    }
}

/// Wraps Apple Secure Enclave `DCAppAttestService` for hardware-backed device attestation.
/// Gracefully returns `.unsupported` on Simulator, macOS, or older devices without crashing.
public enum PangyiAppAttestClient {
    public enum AttestResult: Equatable, Sendable {
        case unsupported
        case ready(keyID: String)
        case attested(keyID: String, attestationObjectBase64: String)
        case assertion(keyID: String, assertionBase64: String)
        case failed(String)
    }

    private static let keyIDAccount = "pangyi.appattest.keyId.v1"

    public static func ensureKeyID() async -> AttestResult {
        #if canImport(DeviceCheck) && os(iOS)
        guard #available(iOS 14.0, *), DCAppAttestService.shared.isSupported else {
            return .unsupported
        }
        if let existing = PangyiKeychainStore.load(account: keyIDAccount), !existing.isEmpty {
            return .ready(keyID: existing)
        }
        do {
            let keyID = try await DCAppAttestService.shared.generateKey()
            _ = PangyiKeychainStore.save(keyID, account: keyIDAccount)
            return .ready(keyID: keyID)
        } catch {
            return .failed(error.localizedDescription)
        }
        #else
        return .unsupported
        #endif
    }

    public static func attest(serverChallenge: String) async -> AttestResult {
        #if canImport(DeviceCheck) && os(iOS) && canImport(CryptoKit)
        guard #available(iOS 14.0, *), DCAppAttestService.shared.isSupported else {
            return .unsupported
        }
        let keyResult = await ensureKeyID()
        guard case .ready(let keyID) = keyResult else {
            return keyResult
        }
        let hash = Data(SHA256.hash(data: Data(serverChallenge.utf8)))
        do {
            let attestation = try await DCAppAttestService.shared.attestKey(keyID, clientDataHash: hash)
            return .attested(keyID: keyID, attestationObjectBase64: attestation.base64EncodedString())
        } catch {
            return .failed(error.localizedDescription)
        }
        #else
        return .unsupported
        #endif
    }
}
