import Foundation

/// Metadata for a versioned, license-verified, on-demand downloadable Russian lexicon pack.
/// Enforces HTTPS-only download URLs, 64-hex SHA256 integrity checks, and explicit CC BY-SA attribution.
public struct LexiconPackEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let version: Int
    public let license: String              // e.g. "CC BY-SA 4.0", "CC BY-SA 3.0"
    public let licenseURL: String
    public let attribution: String
    public let downloadURL: String
    public let byteSize: Int64
    public let sha256: String               // 64 lowercase hex chars
    public let entryCount: Int

    public init(
        id: String,
        titleZh: String,
        titleRu: String,
        version: Int,
        license: String,
        licenseURL: String,
        attribution: String,
        downloadURL: String,
        byteSize: Int64,
        sha256: String,
        entryCount: Int
    ) {
        self.id = id
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.version = version
        self.license = license
        self.licenseURL = licenseURL
        self.attribution = attribution
        self.downloadURL = downloadURL
        self.byteSize = byteSize
        self.sha256 = sha256
        self.entryCount = entryCount
    }

    public var isValidForDownload: Bool {
        guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              version >= 1,
              byteSize > 0,
              entryCount >= 0,
              !license.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !attribution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let dl = URL(string: downloadURL), dl.scheme == "https", dl.host != nil,
              let lic = URL(string: licenseURL), lic.scheme == "https", lic.host != nil,
              Self.isValidSHA256Hex(sha256) else {
            return false
        }
        return true
    }

    public static func isValidSHA256Hex(_ value: String) -> Bool {
        let lower = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lower.count == 64 else { return false }
        return lower.unicodeScalars.allSatisfy {
            (0x30...0x39).contains($0.value) || (0x61...0x66).contains($0.value)
        }
    }
}

public struct LexiconPackManifest: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let updatedAt: String
    public let packs: [LexiconPackEntry]

    public init(schemaVersion: Int, updatedAt: String, packs: [LexiconPackEntry]) {
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.packs = packs
    }

    public static func decode(from data: Data) throws -> LexiconPackManifest {
        let manifest = try JSONDecoder().decode(LexiconPackManifest.self, from: data)
        guard manifest.schemaVersion == 1 else {
            throw ServiceError.invalidResponse
        }
        return manifest
    }

    /// Returns only packs that pass HTTPS, license, attribution, byteSize, and SHA256 validation.
    public var validatedPacks: [LexiconPackEntry] {
        packs.filter(\.isValidForDownload)
    }

    /// Returns true if `candidate` is strictly newer than `installedVersion` and valid to download.
    public static func shouldUpdate(candidate: LexiconPackEntry, installedVersion: Int?) -> Bool {
        guard candidate.isValidForDownload else { return false }
        guard let installedVersion else { return true }
        return candidate.version > installedVersion
    }
}

/// Builds legal, HTTPS-only external dictionary deep-links (opens in browser/Safari, zero scraping).
public enum ExternalDictionarySource: String, CaseIterable, Identifiable, Sendable {
    case wiktionaryRu
    case wiktionaryEn
    case wiktionaryZh

    public var id: String { rawValue }

    public var host: String {
        switch self {
        case .wiktionaryRu: return "ru.wiktionary.org"
        case .wiktionaryEn: return "en.wiktionary.org"
        case .wiktionaryZh: return "zh.wiktionary.org"
        }
    }

    public func title(ru: Bool) -> String {
        switch self {
        case .wiktionaryRu: return ru ? "Викисловарь (RU)" : "俄语维基词典"
        case .wiktionaryEn: return ru ? "Wiktionary (EN)" : "英语维基词典"
        case .wiktionaryZh: return ru ? "Wiktionary (ZH)" : "中文维基词典"
        }
    }

    public var licenseLabel: String { "CC BY-SA 4.0" }

    /// Constructs a safe HTTPS lookup URL for `word` (strips combining acute stress for canonical wiki slugs).
    public func url(for word: String) -> URL? {
        let clean = RussianTextProcessor.stripAcuteAccents(from: word)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .precomposedStringWithCanonicalMapping
        guard !clean.isEmpty, clean.unicodeScalars.count <= 80 else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/wiki/\(clean)"
        return components.url
    }
}


/// On-disk JSON payload format produced by `backend/scripts/build_open_lexicon_pack.mjs`.
public struct DownloadedLexiconPackPayload: Decodable, Equatable, Sendable {
    public let schemaVersion: Int
    public let packId: String
    public let version: Int
    public let license: String
    public let licenseURL: String
    public let attribution: String
    public let entryCount: Int
    public let entries: [Lexeme]

    public static func decode(from data: Data) throws -> DownloadedLexiconPackPayload {
        let payload = try JSONDecoder().decode(DownloadedLexiconPackPayload.self, from: data)
        guard payload.schemaVersion == 1,
              !payload.packId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !payload.license.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !payload.attribution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ServiceError.invalidResponse
        }
        return payload
    }
}
