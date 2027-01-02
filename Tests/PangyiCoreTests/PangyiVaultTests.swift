import Foundation
import Testing
@testable import PangyiCore

#if canImport(CryptoKit)
@Suite("PangyiVault AES-256-GCM Security Tests")
struct PangyiVaultTests {

    @Test("Round-trip compressed and uncompressed multi-chunk seal/unseal")
    func roundTripSealUnseal() throws {
        let sampleText = String(repeating: "旁译俄语 · Привет, Транссибирский экспресс! ", count: 1500)
        let plaintext = Data(sampleText.utf8)

        let sealedCompressed = try PangyiVault.sealData(plaintext, compress: true, chunkSize: 8192)
        #expect(sealedCompressed.prefix(4) == PangyiVault.magic)
        #expect(sealedCompressed.count < plaintext.count)
        let restoredCompressed = try PangyiVault.unsealData(sealedCompressed)
        #expect(restoredCompressed == plaintext)

        let sealedRaw = try PangyiVault.sealData(plaintext, compress: false, chunkSize: 8192)
        let restoredRaw = try PangyiVault.unsealData(sealedRaw)
        #expect(restoredRaw == plaintext)
    }

    @Test("Tampered ciphertext or wrong key fails AES-GCM authentication")
    func tamperAndWrongKeyRejection() throws {
        let plaintext = Data("Secret Pangyi Russian curriculum data".utf8)
        var sealed = try PangyiVault.sealData(plaintext, compress: true)

        // Wrong key seed must fail
        let wrongSeed = Data(repeating: 0x42, count: 32)
        #expect(throws: PangyiVaultError.integrityCheckFailed) {
            _ = try PangyiVault.unsealData(sealed, customSeed: wrongSeed)
        }

        // Flipping a single bit in ciphertext/tag must fail
        sealed[sealed.count - 1] ^= 0x01
        #expect(throws: PangyiVaultError.integrityCheckFailed) {
            _ = try PangyiVault.unsealData(sealed)
        }
    }

    @Test("Multi-entry archive seal/unseal in memory")
    func archiveRoundTrip() throws {
        let entries: [String: Data] = [
            "alphabet.json": Data("{\"letters\":33}".utf8),
            "wordbooks.json": Data("{\"books\":[\"A1\",\"A2\",\"B1\"]}".utf8),
            "reading-articles.json": Data("{\"articles\":[]}".utf8)
        ]
        let sealed = try PangyiVault.sealArchive(entries: entries)
        let unpacked = try PangyiVault.unsealArchive(sealed)
        #expect(unpacked == entries)
    }

    @Test("Cross-language interoperability: Swift unseals Python seal_vault.py PYV2 archive")
    func crossLanguagePythonVector() throws {
        let b64 = "UFlWMgECAAAAAAAAAAAAAQAAAAAAAACGkgTfdNOYqTsAAACGAAAAnKbpy6kHSNvKDc6gQipVl19CMzuogsm3JxFRWp1Lkq64KbYol1B0pNwloPhz/FXFY+gmlSuDxDvOg6RcPU4hc3vZPeKUJaZ1EDs+VbOk7ov0IPY93hqGSmExNP0QCzVE0rKA1mkjhQnAfijXb4eA8FK8c8jEV5b+MxrX9LugWFbTXLTbMR/roM8WeLgjEKYNo/ZkjCdQ2UE/PF89Jw=="
        let vaultData = try #require(Data(base64Encoded: b64))
        let entries = try PangyiVault.unsealArchive(vaultData)

        let greeting = try #require(entries["greeting.json"].flatMap { String(data: $0, encoding: .utf8) })
        #expect(greeting == "{\"ru\":\"привет\",\"zh\":\"你好\"}")

        let manifest = try #require(entries["__pangyi_manifest__.json"].flatMap { String(data: $0, encoding: .utf8) })
        #expect(manifest.contains("旁译俄语 · Pangyi"))
    }

    @Test("Streaming file unseal works for multi-chunk binary files")
    func streamingFileUnseal() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pangyi-vault-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let original = Data((0..<120_000).map { UInt8($0 & 0xFF) })
        let sealed = try PangyiVault.sealData(original, purpose: PangyiVault.purposeSingleFile, compress: true, chunkSize: 16_384)
        let vaultURL = tmpDir.appendingPathComponent("pack.pyvault")
        let destURL = tmpDir.appendingPathComponent("unsealed.dat")
        try sealed.write(to: vaultURL)

        let header = try PangyiVault.inspectHeader(at: vaultURL)
        #expect(header.originalSize == UInt64(original.count))
        #expect(header.purpose == PangyiVault.purposeSingleFile)

        try PangyiVault.unsealFile(from: vaultURL, to: destURL)
        let restored = try Data(contentsOf: destURL)
        #expect(restored == original)
    }

    @Test("Rejects adversarial chunkCount and oversized chunk length before allocation")
    func rejectsExcessiveChunkHeaderAndChunkLengths() {
        // 1. Excessive chunkCount in header (> maxChunkCount)
        var badHeader = Data("PYV2".utf8)
        badHeader.append(contentsOf: [PangyiVault.flagRaw, PangyiVault.purposeSingleFile, 0, 0])
        var hugeChunks = (PangyiVault.maxChunkCount + 1).bigEndian
        badHeader.append(Data(bytes: &hugeChunks, count: 8))
        var origSize = UInt64(100).bigEndian
        badHeader.append(Data(bytes: &origSize, count: 8))
        badHeader.append(Data(repeating: 0xAB, count: 8)) // 8-byte salt -> total 32 bytes

        #expect(throws: PangyiVaultError.invalidHeader) {
            _ = try PangyiVault.unsealData(badHeader)
        }

        // 2. Valid header (1 chunk) with oversized plainLen (> maxChunkPlainBytes)
        var badChunk = Data("PYV2".utf8)
        badChunk.append(contentsOf: [PangyiVault.flagRaw, PangyiVault.purposeSingleFile, 0, 0])
        var oneChunk = UInt64(1).bigEndian
        badChunk.append(Data(bytes: &oneChunk, count: 8))
        badChunk.append(Data(bytes: &origSize, count: 8))
        badChunk.append(Data(repeating: 0xCD, count: 8))
        var hugePlain = UInt32(PangyiVault.maxChunkPlainBytes + 1).bigEndian
        var validCipher = UInt32(64).bigEndian
        badChunk.append(Data(bytes: &hugePlain, count: 4))
        badChunk.append(Data(bytes: &validCipher, count: 4))
        badChunk.append(Data(repeating: 0x00, count: 64))

        #expect(throws: PangyiVaultError.invalidHeader) {
            _ = try PangyiVault.unsealData(badChunk)
        }
    }
}
#endif
