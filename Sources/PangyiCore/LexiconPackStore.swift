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
/// transparent `.pyvault` AES-256-GCM unsealing, and safe removal of lexicon packs.
public struct LexiconPackStore: Sendable {
    public static let shared = LexiconPackStore()

    private static let sqliteMagicHeader = Data("SQLite format 3\0".utf8)

    private let directoryURL: URL
    private let bundledDirectoryURL: URL?
    private let vaultCacheDirectoryURL: URL

    public init(directoryURL: URL? = nil, bundledDirectoryURL: URL? = nil) {
        if let directoryURL {
            self.directoryURL = directoryURL
            self.bundledDirectoryURL = bundledDirectoryURL
            self.vaultCacheDirectoryURL = directoryURL
                .deletingLastPathComponent()
                .appendingPathComponent(".vcache", isDirectory: true)
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let base = appSupport.appendingPathComponent("Pangyi", isDirectory: true)
            self.directoryURL = base.appendingPathComponent("LexiconPacks", isDirectory: true)
            self.vaultCacheDirectoryURL = base.appendingPathComponent(".vcache", isDirectory: true)
            self.bundledDirectoryURL = bundledDirectoryURL ?? Bundle.main.resourceURL?.appendingPathComponent("BundledLexiconPacks", isDirectory: true)
        }
    }

    private func candidateFiles(in dir: URL?) -> [URL] {
        guard let dir,
              let files = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }
        return files.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    public func isBundledPack(id: String) -> Bool {
        let safeID = Self.sanitizedFilename(id)
        return candidateFiles(in: bundledDirectoryURL).contains {
            $0.deletingPathExtension().lastPathComponent == safeID
                || $0.deletingPathExtension().lastPathComponent == id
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

    public static func isSQLiteManifestEntry(_ entry: LexiconPackEntry) -> Bool {
        let lower = entry.downloadURL.lowercased()
        return lower.hasSuffix(".sqlite") || lower.hasSuffix(".sqlite3") || lower.hasSuffix(".db")
    }

    /// Resolves a `.pyvault` file by streaming-decrypting it into the hardware-protected,
    /// backup-excluded `.vcache` directory on first access, returning the local SQLite URL.
    private func resolvePlayableSQLiteURL(for file: URL) -> URL? {
        let ext = file.pathExtension.lowercased()
        if ["sqlite", "sqlite3", "db"].contains(ext) {
            return file
        }
        guard ext == "pyvault" else { return nil }
        guard let header = try? PangyiVault.inspectHeader(at: file),
              header.purpose == PangyiVault.purposeSingleFile,
              header.originalSize > 0 else {
            return nil
        }

        let saltHex = header.fileSalt.map { String(format: "%02x", $0) }.joined()
        let fingerprintInput = Data("\(file.deletingPathExtension().lastPathComponent)|\(header.originalSize)|\(saltHex)".utf8)
        let obfuscatedName = (Self.sha256Hex(of: fingerprintInput) ?? saltHex).prefix(20)
        let cachedURL = vaultCacheDirectoryURL.appendingPathComponent("\(obfuscatedName).dat")

        if FileManager.default.fileExists(atPath: cachedURL.path),
           let attrs = try? FileManager.default.attributesOfItem(atPath: cachedURL.path),
           let existingSize = attrs[.size] as? NSNumber,
           existingSize.uint64Value == header.originalSize {
            return cachedURL
        }

        do {
            try PangyiVault.unsealFile(from: file, to: cachedURL)
            return cachedURL
        } catch {
            return nil
        }
    }

    /// Verifies manifest metadata, byte size, SHA256 digest, and payload schema (`.json` or `.sqlite`)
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

        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let safeID = Self.sanitizedFilename(manifestEntry.id)

        if Self.isSQLiteManifestEntry(manifestEntry) {
            guard data.count >= Self.sqliteMagicHeader.count,
                  data.prefix(Self.sqliteMagicHeader.count) == Self.sqliteMagicHeader else {
                throw LexiconPackStoreError.invalidPayload
            }
            let stagingURL = directoryURL.appendingPathComponent(".\(safeID)-\(UUID().uuidString).tmp.sqlite")
            defer { try? FileManager.default.removeItem(at: stagingURL) }
            try data.write(to: stagingURL, options: .atomic)
            guard let store = SQLiteLexiconStore(databaseURL: stagingURL),
                  let meta = store.metadata(),
                  meta.entryCount > 0 else {
                throw LexiconPackStoreError.invalidPayload
            }
            let targetURL = directoryURL.appendingPathComponent("\(safeID).sqlite")
            if FileManager.default.fileExists(atPath: targetURL.path) {
                _ = try FileManager.default.replaceItemAt(targetURL, withItemAt: stagingURL)
            } else {
                try FileManager.default.moveItem(at: stagingURL, to: targetURL)
            }
            return DownloadedLexiconPackPayload(
                schemaVersion: 1,
                packId: manifestEntry.id,
                version: manifestEntry.version,
                license: meta.license.isEmpty ? manifestEntry.license : meta.license,
                licenseURL: manifestEntry.licenseURL,
                attribution: meta.attribution.isEmpty ? manifestEntry.attribution : meta.attribution,
                entryCount: meta.entryCount,
                entries: []
            )
        }

        let payload: DownloadedLexiconPackPayload
        do {
            payload = try DownloadedLexiconPackPayload.decode(from: data)
        } catch {
            throw LexiconPackStoreError.invalidPayload
        }
        let targetURL = directoryURL.appendingPathComponent("\(safeID).json")
        try data.write(to: targetURL, options: .atomic)
        return payload
    }

    /// Lists all installed JSON, SQLite, and `.pyvault` packs (both pre-bundled in app IPA and user-downloaded).
    public func loadAllInstalledPacks() -> [DownloadedLexiconPackPayload] {
        // User-installed packs override bundled packs with the same packId.
        var byID: [String: DownloadedLexiconPackPayload] = [:]
        let orderedFiles = candidateFiles(in: bundledDirectoryURL) + candidateFiles(in: directoryURL)
        for file in orderedFiles {
            let ext = file.pathExtension.lowercased()
            if ext == "json" {
                if let data = try? Data(contentsOf: file),
                   let pack = try? DownloadedLexiconPackPayload.decode(from: data) {
                    byID[pack.packId] = pack
                }
            } else if let playableURL = resolvePlayableSQLiteURL(for: file),
                      let store = SQLiteLexiconStore(databaseURL: playableURL),
                      let meta = store.metadata() {
                let packId = file.deletingPathExtension().lastPathComponent
                byID[packId] = DownloadedLexiconPackPayload(
                    schemaVersion: 1,
                    packId: packId,
                    version: 2,
                    license: meta.license.isEmpty ? "CC BY-SA 4.0" : meta.license,
                    licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
                    attribution: meta.attribution,
                    entryCount: meta.entryCount,
                    entries: []
                )
            }
        }
        return byID.values.sorted { $0.packId < $1.packId }
    }

    /// Opens all pre-bundled (including `.pyvault`) and user-installed read-only SQLite lexicon databases.
    public func loadAllInstalledSQLiteStores() -> [SQLiteLexiconStore] {
        var urlByID: [String: URL] = [:]
        let orderedFiles = candidateFiles(in: bundledDirectoryURL) + candidateFiles(in: directoryURL)
        for file in orderedFiles {
            guard let playableURL = resolvePlayableSQLiteURL(for: file) else { continue }
            let packId = file.deletingPathExtension().lastPathComponent
            urlByID[packId] = playableURL
        }
        return urlByID.keys.sorted().compactMap { key in
            urlByID[key].flatMap { SQLiteLexiconStore(databaseURL: $0) }
        }
    }

    public func removePack(id: String) {
        let safeID = Self.sanitizedFilename(id)
        for ext in ["json", "sqlite", "sqlite3", "db", "pyvault"] {
            let targetURL = directoryURL.appendingPathComponent("\(safeID).\(ext)")
            try? FileManager.default.removeItem(at: targetURL)
        }
    }

    private static func sanitizedFilename(_ id: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = id.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let result = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return result.isEmpty ? "pack" : result
    }
}
