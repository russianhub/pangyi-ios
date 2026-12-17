import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

public enum LexiconPackStoreError: Error, Equatable, Sendable {
    case invalidManifestEntry
    case sizeMismatch(expected: Int64, actual: Int64)
    case sha256Mismatch
    case invalidPayload
}

/// Manages on-disk storage, SHA256 integrity verification, atomic replacement,
/// and safe removal of on-demand open-licensed lexicon packs.
public struct LexiconPackStore: Sendable {
    public static let shared = LexiconPackStore()

    private let directoryURL: URL

    public init(directoryURL: URL? = nil) {
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directoryURL = appSupport
                .appendingPathComponent("Pangyi", isDirectory: true)
                .appendingPathComponent("LexiconPacks", isDirectory: true)
        }
    }

    public static func sha256Hex(of data: Data) -> String? {
        #if canImport(CryptoKit)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
        #else
        return nil
        #endif
    }

    /// Verifies manifest metadata, byte size, SHA256 digest, and JSON payload schema
    /// before atomically writing the pack to disk. Never overwrites existing valid packs on failure.
    @discardableResult
    public func install(data: Data, manifestEntry: LexiconPackEntry) throws -> DownloadedLexiconPackPayload {
        guard manifestEntry.isValidForDownload else {
            throw LexiconPackStoreError.invalidManifestEntry
        }
        let actualSize = Int64(data.count)
        guard actualSize == manifestEntry.byteSize else {
            throw LexiconPackStoreError.sizeMismatch(expected: manifestEntry.byteSize, actual: actualSize)
        }
        if let actualHash = Self.sha256Hex(of: data) {
            guard actualHash == manifestEntry.sha256.lowercased() else {
                throw LexiconPackStoreError.sha256Mismatch
            }
        }
        let payload: DownloadedLexiconPackPayload
        do {
            payload = try DownloadedLexiconPackPayload.decode(from: data)
        } catch {
            throw LexiconPackStoreError.invalidPayload
        }

        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let safeID = Self.sanitizedFilename(manifestEntry.id)
        let targetURL = directoryURL.appendingPathComponent("\(safeID).json")
        try data.write(to: targetURL, options: .atomic)
        return payload
    }

    public func loadAllInstalledPacks() -> [DownloadedLexiconPackPayload] {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var packs: [DownloadedLexiconPackPayload] = []
        for file in files where file.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: file),
               let pack = try? DownloadedLexiconPackPayload.decode(from: data) {
                packs.append(pack)
            }
        }
        return packs.sorted { $0.packId < $1.packId }
    }

    public func removePack(id: String) {
        let safeID = Self.sanitizedFilename(id)
        let targetURL = directoryURL.appendingPathComponent("\(safeID).json")
        try? FileManager.default.removeItem(at: targetURL)
    }

    private static func sanitizedFilename(_ id: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = id.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let result = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return result.isEmpty ? "pack" : result
    }
}
