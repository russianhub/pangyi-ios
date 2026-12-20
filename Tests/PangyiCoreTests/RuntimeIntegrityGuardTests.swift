import Foundation
import Testing
@testable import PangyiCore

@Suite("RuntimeIntegrityGuard & App Attest Tests")
struct RuntimeIntegrityGuardTests {

    @Test("Detects known dynamic instrumentation & hooking libraries")
    func detectsSuspiciousDylibs() {
        let cleanPaths = [
            "/usr/lib/libSystem.B.dylib",
            "/System/Library/Frameworks/SwiftUI.framework/SwiftUI",
            "/private/var/containers/Bundle/Application/Pangyi.app/Pangyi"
        ]
        #expect(RuntimeIntegrityGuard.detectSuspiciousLibraries(in: cleanPaths).isEmpty)

        let injectedPaths = cleanPaths + [
            "/usr/lib/TweakInject/FridaGadget.dylib",
            "/Library/MobileSubstrate/CydiaSubstrate.framework/CydiaSubstrate"
        ]
        let hits = RuntimeIntegrityGuard.detectSuspiciousLibraries(in: injectedPaths)
        #expect(hits == ["CydiaSubstrate", "FridaGadget.dylib"])
    }

    @Test("Validates allowed Pangyi bundle identifiers")
    func validatesBundleIdentifiers() {
        #expect(RuntimeIntegrityGuard.isBundleIdentifierAllowed("com.russianhub.pangyi.ios"))
        #expect(RuntimeIntegrityGuard.isBundleIdentifierAllowed("com.pangyi.russian"))
        #expect(!RuntimeIntegrityGuard.isBundleIdentifierAllowed("com.cloner.fakeapp"))
        #expect(!RuntimeIntegrityGuard.isBundleIdentifierAllowed(nil))
    }

    @Test("Only flags tampering on production devices and formats X-PY-Integrity header")
    func reportTamperScopingAndHeader() {
        let debugReport = RuntimeIntegrityReport(
            environment: .debugBuild,
            isDebuggerAttached: true,
            injectedLibraries: ["FridaGadget.dylib"],
            bundleIDValid: false,
            isVaultActive: false,
            isAppAttestSupported: false
        )
        #expect(!debugReport.isTampered)
        #expect(debugReport.headerValue == "v=1;env=debug;state=clean;attest=no;vault=off")

        let prodFlagged = RuntimeIntegrityReport(
            environment: .productionDevice,
            isDebuggerAttached: false,
            injectedLibraries: ["FridaGadget.dylib"],
            bundleIDValid: true,
            isVaultActive: true,
            isAppAttestSupported: true
        )
        #expect(prodFlagged.isTampered)
        #expect(prodFlagged.headerValue == "v=1;env=prod;state=flagged;attest=yes;vault=on")

        let prodClean = RuntimeIntegrityReport(
            environment: .productionDevice,
            isDebuggerAttached: false,
            injectedLibraries: [],
            bundleIDValid: true,
            isVaultActive: true,
            isAppAttestSupported: true
        )
        #expect(!prodClean.isTampered)
        #expect(prodClean.headerValue == "v=1;env=prod;state=clean;attest=yes;vault=on")
    }

    @Test("App Attest client degrades gracefully outside physical iOS devices")
    func appAttestGracefulFallback() async {
        let res = await PangyiAppAttestClient.ensureKeyID()
        #expect(res == .unsupported)
    }
}
