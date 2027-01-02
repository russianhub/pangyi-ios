import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

public enum PangyiVaultError: Error, Equatable, Sendable {
    case cryptoUnavailable
    case invalidHeader
    case truncatedData
    case integrityCheckFailed
    case decompressionFailed
    case invalidArchive
    case ioFailure
}

/// High-security AES-256-GCM + RFC 1951 raw-DEFLATE streaming binary vault (`PYV2`).
///
/// Protects Pangyi proprietary offline courses, wordbooks, and bundled SQLite lexicon packs
/// from casual IPA extraction, static string inspection, and unauthorized redistribution.
///
/// Format (`PYV2`):
/// - Header (32 bytes):
///   - [0..4]   ASCII magic "PYV2"
///   - [4]      Flags: 0x00 = raw, 0x01 = raw-deflate compressed per chunk
///   - [5]      Purpose: 0x01 = single binary file (e.g. SQLite pack), 0x02 = multi-entry archive
///   - [6..8]   Reserved (0x00, 0x00)
///   - [8..16]  chunkCount (UInt64 big-endian)
///   - [16..24] originalSize (UInt64 big-endian)
///   - [24..32] per-file 8-byte random salt
/// - Chunks (repeated chunkCount times):
///   - [0..4]   plainChunkLen (UInt32 big-endian)
///   - [4..8]   cipherChunkLen (UInt32 big-endian, length of nonce(12) + ciphertext + tag(16))
///   - [8..]    AES-256-GCM combined box (12-byte nonce || ciphertext || 16-byte tag)
///   - AAD:     "PYV2" || flags || purpose || salt(8) || UInt64(chunkIndex).bigEndian
public enum PangyiVault {
    public static let magic = Data("PYV2".utf8)
    public static let headerSize = 32
    public static let defaultChunkSize = 1_048_576 // 1 MiB plaintext per chunk
    public static let maxChunkPlainBytes = 16 * 1024 * 1024 // 16 MiB per-chunk plaintext ceiling
    public static let maxChunkCipherBytes = maxChunkPlainBytes + 64 * 1024
    public static let maxChunkCount: UInt64 = 4_096 // Up to 4 GiB at 1 MiB chunks
    public static let flagCompressed: UInt8 = 0x01
    public static let flagRaw: UInt8 = 0x00
    public static let purposeSingleFile: UInt8 = 0x01
    public static let purposeArchive: UInt8 = 0x02

    // Split obfuscated root key shards (reconstructed at runtime via rotating XOR; no plaintext key strings).
    private static let shardA: [UInt8] = [0x9E, 0x69, 0xD7, 0xCA, 0x62, 0x39, 0x26, 0xEC]
    private static let shardB: [UInt8] = [0x1C, 0xE7, 0xC6, 0x1E, 0xEC, 0x9F, 0x7A, 0x31]
    private static let shardC: [UInt8] = [0x4D, 0xA8, 0x2B, 0x75, 0x9E, 0xD3, 0x64, 0x18]
    private static let shardD: [UInt8] = [0xF1, 0x82, 0x3E, 0x5B, 0x20, 0x77, 0xC9, 0x4A]

    private static let hkdfSaltPrefix = Data("py.vault.v2.salt:".utf8)
    private static let hkdfInfo = Data("com.pangyi.ios.vault.aes256gcm.v2".utf8)

    /// Reconstructs the 32-byte master key material from obfuscated shards.
    internal static func reconstructMasterSeed() -> Data {
        var combined: [UInt8] = []
        combined.reserveCapacity(32)
        let shards = [shardA, shardB, shardC, shardD]
        for (shardIndex, shard) in shards.enumerated() {
            for (offset, byte) in shard.enumerated() {
                let globalIndex = shardIndex * 8 + offset
                let mask = UInt8((globalIndex &* 0x5D) & 0xFF) ^ UInt8((0xA7 &+ shardIndex &* 0x1F) & 0xFF)
                combined.append(byte ^ mask)
            }
        }
        return Data(combined)
    }

    #if canImport(CryptoKit)
    private static func deriveKey(fileSalt: Data, customSeed: Data? = nil) -> SymmetricKey {
        let seed = customSeed ?? reconstructMasterSeed()
        let ikm = SymmetricKey(data: seed)
        var salt = hkdfSaltPrefix
        salt.append(fileSalt)
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: salt,
            info: hkdfInfo,
            outputByteCount: 32
        )
    }
    #endif

    private static func buildAAD(flags: UInt8, purpose: UInt8, salt: Data, chunkIndex: UInt64) -> Data {
        var aad = Data()
        aad.reserveCapacity(22)
        aad.append(magic)
        aad.append(flags)
        aad.append(purpose)
        aad.append(salt)
        var idxBE = chunkIndex.bigEndian
        withUnsafeBytes(of: &idxBE) { aad.append(contentsOf: $0) }
        return aad
    }

    // MARK: - In-Memory Seal & Unseal

    public static func sealData(
        _ plaintext: Data,
        purpose: UInt8 = purposeSingleFile,
        compress: Bool = true,
        chunkSize: Int = defaultChunkSize,
        customSeed: Data? = nil
    ) throws -> Data {
        #if canImport(CryptoKit)
        let effectiveChunkSize = max(4096, chunkSize)
        var saltBytes = [UInt8](repeating: 0, count: 8)
        for i in 0..<8 { saltBytes[i] = UInt8.random(in: 0...255) }
        let fileSalt = Data(saltBytes)
        let key = deriveKey(fileSalt: fileSalt, customSeed: customSeed)

        let totalBytes = plaintext.count
        let chunkCount: UInt64 = totalBytes == 0
            ? 0
            : UInt64((totalBytes + effectiveChunkSize - 1) / effectiveChunkSize)
        let flags: UInt8 = compress ? flagCompressed : flagRaw

        var out = Data()
        out.append(magic)
        out.append(flags)
        out.append(purpose)
        out.append(contentsOf: [0x00, 0x00])
        var ccBE = chunkCount.bigEndian
        withUnsafeBytes(of: &ccBE) { out.append(contentsOf: $0) }
        var origBE = UInt64(totalBytes).bigEndian
        withUnsafeBytes(of: &origBE) { out.append(contentsOf: $0) }
        out.append(fileSalt)

        var offset = 0
        var chunkIdx: UInt64 = 0
        while offset < totalBytes {
            let end = min(offset + effectiveChunkSize, totalBytes)
            let plainChunk = plaintext.subdata(in: offset..<end)
            let payloadToEncrypt: Data
            if compress {
                payloadToEncrypt = try (plainChunk as NSData).compressed(using: .zlib) as Data
            } else {
                payloadToEncrypt = plainChunk
            }
            let aad = buildAAD(flags: flags, purpose: purpose, salt: fileSalt, chunkIndex: chunkIdx)
            let sealedBox = try AES.GCM.seal(payloadToEncrypt, using: key, authenticating: aad)
            guard let combined = sealedBox.combined else {
                throw PangyiVaultError.cryptoUnavailable
            }

            var pLenBE = UInt32(plainChunk.count).bigEndian
            withUnsafeBytes(of: &pLenBE) { out.append(contentsOf: $0) }
            var cLenBE = UInt32(combined.count).bigEndian
            withUnsafeBytes(of: &cLenBE) { out.append(contentsOf: $0) }
            out.append(combined)

            offset = end
            chunkIdx += 1
        }
        return out
        #else
        throw PangyiVaultError.cryptoUnavailable
        #endif
    }

    public static func unsealData(_ vaultData: Data, customSeed: Data? = nil) throws -> Data {
        #if canImport(CryptoKit)
        guard vaultData.count >= headerSize else {
            throw PangyiVaultError.invalidHeader
        }
        guard vaultData.prefix(4) == magic else {
            throw PangyiVaultError.invalidHeader
        }
        let flags = vaultData[4]
        let purpose = vaultData[5]
        let chunkCount = readUInt64BE(vaultData, at: 8)
        let originalSize = readUInt64BE(vaultData, at: 16)
        let fileSalt = vaultData.subdata(in: 24..<32)
        guard chunkCount <= maxChunkCount else {
            throw PangyiVaultError.invalidHeader
        }

        let key = deriveKey(fileSalt: fileSalt, customSeed: customSeed)

        var output = Data()
        if originalSize > 0 && originalSize <= 64 * 1024 * 1024 {
            output.reserveCapacity(Int(originalSize))
        }

        var cursor = headerSize
        for chunkIdx in 0..<chunkCount {
            guard cursor + 8 <= vaultData.count else {
                throw PangyiVaultError.truncatedData
            }
            let plainLen = Int(readUInt32BE(vaultData, at: cursor))
            let cipherLen = Int(readUInt32BE(vaultData, at: cursor + 4))
            cursor += 8

            guard plainLen <= maxChunkPlainBytes, cipherLen <= maxChunkCipherBytes else {
                throw PangyiVaultError.invalidHeader
            }
            guard cipherLen >= 28, cursor + cipherLen <= vaultData.count else {
                throw PangyiVaultError.truncatedData
            }
            let combined = vaultData.subdata(in: cursor..<(cursor + cipherLen))
            cursor += cipherLen

            let aad = buildAAD(flags: flags, purpose: purpose, salt: fileSalt, chunkIndex: chunkIdx)
            let decrypted: Data
            do {
                let box = try AES.GCM.SealedBox(combined: combined)
                decrypted = try AES.GCM.open(box, using: key, authenticating: aad)
            } catch {
                throw PangyiVaultError.integrityCheckFailed
            }

            let plainChunk: Data
            if (flags & flagCompressed) != 0 {
                do {
                    plainChunk = try (decrypted as NSData).decompressed(using: .zlib) as Data
                } catch {
                    throw PangyiVaultError.decompressionFailed
                }
            } else {
                plainChunk = decrypted
            }

            guard plainChunk.count == plainLen else {
                throw PangyiVaultError.integrityCheckFailed
            }
            output.append(plainChunk)
        }

        guard UInt64(output.count) == originalSize else {
            throw PangyiVaultError.integrityCheckFailed
        }
        return output
        #else
        throw PangyiVaultError.cryptoUnavailable
        #endif
    }

    // MARK: - Streaming File Unseal (Low-Memory for 150MB+ SQLite Packs)

    public struct VaultHeaderInfo: Sendable, Equatable {
        public let flags: UInt8
        public let purpose: UInt8
        public let chunkCount: UInt64
        public let originalSize: UInt64
        public let fileSalt: Data
    }

    public static func inspectHeader(at url: URL) throws -> VaultHeaderInfo {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let header = try handle.read(upToCount: headerSize), header.count == headerSize else {
            throw PangyiVaultError.invalidHeader
        }
        guard header.prefix(4) == magic else {
            throw PangyiVaultError.invalidHeader
        }
        return VaultHeaderInfo(
            flags: header[4],
            purpose: header[5],
            chunkCount: readUInt64BE(header, at: 8),
            originalSize: readUInt64BE(header, at: 16),
            fileSalt: header.subdata(in: 24..<32)
        )
    }

    /// Streams and decrypts a `.pyvault` file to `destinationURL` using ~2.5 MiB peak memory.
    /// Applies atomic replacement, `NSFileProtectionComplete`, and `isExcludedFromBackup = true`.
    public static func unsealFile(
        from sourceURL: URL,
        to destinationURL: URL,
        customSeed: Data? = nil
    ) throws {
        #if canImport(CryptoKit)
        let reader = try FileHandle(forReadingFrom: sourceURL)
        defer { try? reader.close() }

        guard let header = try reader.read(upToCount: headerSize), header.count == headerSize else {
            throw PangyiVaultError.invalidHeader
        }
        guard header.prefix(4) == magic else {
            throw PangyiVaultError.invalidHeader
        }
        let flags = header[4]
        let purpose = header[5]
        let chunkCount = readUInt64BE(header, at: 8)
        let originalSize = readUInt64BE(header, at: 16)
        let fileSalt = header.subdata(in: 24..<32)
        guard chunkCount <= maxChunkCount else {
            throw PangyiVaultError.invalidHeader
        }

        let key = deriveKey(fileSalt: fileSalt, customSeed: customSeed)

        let parentDir = destinationURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
        let stagingURL = parentDir.appendingPathComponent(".\(UUID().uuidString).tmp")
        FileManager.default.createFile(atPath: stagingURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: stagingURL) }

        let writer = try FileHandle(forWritingTo: stagingURL)
        var totalWritten: UInt64 = 0

        do {
            for chunkIdx in 0..<chunkCount {
                try autoreleasepool {
                    guard let lenBuf = try reader.read(upToCount: 8), lenBuf.count == 8 else {
                        throw PangyiVaultError.truncatedData
                    }
                    let plainLen = Int(readUInt32BE(lenBuf, at: 0))
                    let cipherLen = Int(readUInt32BE(lenBuf, at: 4))
                    guard plainLen <= maxChunkPlainBytes, cipherLen <= maxChunkCipherBytes else {
                        throw PangyiVaultError.invalidHeader
                    }
                    guard cipherLen >= 28 else {
                        throw PangyiVaultError.truncatedData
                    }
                    guard let combined = try reader.read(upToCount: cipherLen), combined.count == cipherLen else {
                        throw PangyiVaultError.truncatedData
                    }

                    let aad = buildAAD(flags: flags, purpose: purpose, salt: fileSalt, chunkIndex: chunkIdx)
                    let decrypted: Data
                    do {
                        let box = try AES.GCM.SealedBox(combined: combined)
                        decrypted = try AES.GCM.open(box, using: key, authenticating: aad)
                    } catch {
                        throw PangyiVaultError.integrityCheckFailed
                    }

                    let plainChunk: Data
                    if (flags & flagCompressed) != 0 {
                        do {
                            plainChunk = try (decrypted as NSData).decompressed(using: .zlib) as Data
                        } catch {
                            throw PangyiVaultError.decompressionFailed
                        }
                    } else {
                        plainChunk = decrypted
                    }

                    guard plainChunk.count == plainLen else {
                        throw PangyiVaultError.integrityCheckFailed
                    }
                    try writer.write(contentsOf: plainChunk)
                    totalWritten += UInt64(plainChunk.count)
                }
            }
            try writer.close()
        } catch {
            try? writer.close()
            throw error
        }

        guard totalWritten == originalSize else {
            throw PangyiVaultError.integrityCheckFailed
        }

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            _ = try FileManager.default.replaceItemAt(destinationURL, withItemAt: stagingURL)
        } else {
            try FileManager.default.moveItem(at: stagingURL, to: destinationURL)
        }

        // Harden decrypted cache file: hardware file protection + exclude from iCloud/iTunes backup.
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        var mutableDest = destinationURL
        try? mutableDest.setResourceValues(resourceValues)
        #if os(iOS)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: destinationURL.path
        )
        #endif
        #else
        throw PangyiVaultError.cryptoUnavailable
        #endif
    }

    // MARK: - Multi-Entry Archive Pack / Unpack (Offline JSON Vault)

    /// Packs named resources into a single binary archive and seals with AES-256-GCM.
    public static func sealArchive(
        entries: [String: Data],
        compress: Bool = true,
        customSeed: Data? = nil
    ) throws -> Data {
        var raw = Data()
        let sortedKeys = entries.keys.sorted()
        var countBE = UInt32(sortedKeys.count).bigEndian
        withUnsafeBytes(of: &countBE) { raw.append(contentsOf: $0) }

        for key in sortedKeys {
            guard let value = entries[key] else { continue }
            let nameData = Data(key.utf8)
            guard nameData.count <= Int(UInt16.max) else {
                throw PangyiVaultError.invalidArchive
            }
            var nameLenBE = UInt16(nameData.count).bigEndian
            withUnsafeBytes(of: &nameLenBE) { raw.append(contentsOf: $0) }
            raw.append(nameData)

            var dataLenBE = UInt32(value.count).bigEndian
            withUnsafeBytes(of: &dataLenBE) { raw.append(contentsOf: $0) }
            raw.append(value)
        }
        return try sealData(raw, purpose: purposeArchive, compress: compress, customSeed: customSeed)
    }

    /// Unseals a multi-entry `.pyvault` archive purely in memory.
    public static func unsealArchive(_ vaultData: Data, customSeed: Data? = nil) throws -> [String: Data] {
        let raw = try unsealData(vaultData, customSeed: customSeed)
        guard raw.count >= 4 else { throw PangyiVaultError.invalidArchive }
        let entryCount = Int(readUInt32BE(raw, at: 0))
        var cursor = 4
        var result: [String: Data] = [:]
        result.reserveCapacity(entryCount)

        for _ in 0..<entryCount {
            guard cursor + 2 <= raw.count else { throw PangyiVaultError.invalidArchive }
            let nameLen = Int(readUInt16BE(raw, at: cursor))
            cursor += 2
            guard cursor + nameLen + 4 <= raw.count else { throw PangyiVaultError.invalidArchive }
            let nameData = raw.subdata(in: cursor..<(cursor + nameLen))
            guard let name = String(data: nameData, encoding: .utf8) else {
                throw PangyiVaultError.invalidArchive
            }
            cursor += nameLen
            let dataLen = Int(readUInt32BE(raw, at: cursor))
            cursor += 4
            guard cursor + dataLen <= raw.count else { throw PangyiVaultError.invalidArchive }
            let value = raw.subdata(in: cursor..<(cursor + dataLen))
            cursor += dataLen
            result[name] = value
        }
        return result
    }

    // MARK: - Big-Endian Helpers

    private static func readUInt16BE(_ data: Data, at offset: Int) -> UInt16 {
        let b0 = UInt16(data[data.startIndex + offset]) << 8
        let b1 = UInt16(data[data.startIndex + offset + 1])
        return b0 | b1
    }

    private static func readUInt32BE(_ data: Data, at offset: Int) -> UInt32 {
        let s = data.startIndex + offset
        return (UInt32(data[s]) << 24)
            | (UInt32(data[s + 1]) << 16)
            | (UInt32(data[s + 2]) << 8)
            | UInt32(data[s + 3])
    }

    private static func readUInt64BE(_ data: Data, at offset: Int) -> UInt64 {
        let hi = UInt64(readUInt32BE(data, at: offset))
        let lo = UInt64(readUInt32BE(data, at: offset + 4))
        return (hi << 32) | lo
    }
}

/// Thread-safe in-memory provider for Pangyi's encrypted offline course & core-lexicon vault (`vault.pyvault`).
///
/// In Release builds, all 12 `OfflineData/*.json` files are sealed into a single encrypted `vault.pyvault`
/// and decrypted strictly in RAM — zero plaintext JSON files exist inside `Pangyi.app` or on device disk.
/// Falls back transparently to bundled `.json` files in DEBUG/unit-test environments when `vault.pyvault` is absent.
public final class OfflineVaultStore: @unchecked Sendable {
    public static let shared = OfflineVaultStore()

    private let lock = NSLock()
    private var cachedEntries: [String: Data]?
    private var didAttemptLoad = false
    private let bundle: Bundle

    public init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    /// Loads a resource (e.g. `name: "wordbooks", ext: "json"`) from `vault.pyvault` in RAM first,
    /// falling back to a plain bundle resource only if not found in the vault.
    public func resourceData(named name: String, withExtension ext: String = "json") -> Data? {
        let key = ext.isEmpty ? name : "\(name).\(ext)"
        if let fromVault = entriesFromVault()[key] {
            return fromVault
        }
        if let url = bundle.url(forResource: name, withExtension: ext),
           let data = try? Data(contentsOf: url) {
            return data
        }
        return nil
    }

    /// Returns whether the encrypted in-memory vault (`vault.pyvault`) is active.
    public var isEncryptedVaultActive: Bool {
        !entriesFromVault().isEmpty
    }

    private func entriesFromVault() -> [String: Data] {
        lock.lock()
        defer { lock.unlock() }
        if didAttemptLoad {
            return cachedEntries ?? [:]
        }
        didAttemptLoad = true

        let candidates: [URL?] = [
            bundle.url(forResource: "vault", withExtension: "pyvault"),
            bundle.resourceURL?.appendingPathComponent("OfflineData/vault.pyvault"),
            bundle.resourceURL?.appendingPathComponent("vault.pyvault")
        ]
        for candidate in candidates {
            guard let url = candidate,
                  FileManager.default.fileExists(atPath: url.path),
                  let raw = try? Data(contentsOf: url),
                  let entries = try? PangyiVault.unsealArchive(raw) else {
                continue
            }
            cachedEntries = entries
            return entries
        }
        cachedEntries = [:]
        return [:]
    }
}
