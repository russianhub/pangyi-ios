import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum Language: String, Codable, Sendable {
    case chinese = "zh-Hans"
    case russian = "ru"

    public var opposite: Language { self == .chinese ? .russian : .chinese }
}

public struct TranslationQuotaInfo: Decodable, Equatable, Sendable {
    public let tier: String?
    public let used: Int?
    public let limit: Int?
    public let remaining: Int?

    public init(tier: String? = nil, used: Int? = nil, limit: Int? = nil, remaining: Int? = nil) {
        self.tier = tier
        self.used = used
        self.limit = limit
        self.remaining = remaining
    }
}

public struct Translation: Decodable, Equatable, Sendable {
    public let translation: String
    public let quota: TranslationQuotaInfo?

    public init(translation: String, quota: TranslationQuotaInfo? = nil) {
        self.translation = translation
        self.quota = quota
    }
}

public enum NetworkFailureCategory: String, Codable, Equatable, Sendable {
    case dns
    case connection
    case tls
    case timeout
    case offline
    case api
    case database
    case model
    case quota
    case disabled
    case unconfigured
    case unknown
}

public struct TranslationDiagnostic: Error, Equatable, Sendable {
    public let category: NetworkFailureCategory
    public let serviceError: ServiceError
    public let httpStatus: Int?
    public let serverErrorCode: String?

    public init(
        category: NetworkFailureCategory,
        serviceError: ServiceError,
        httpStatus: Int? = nil,
        serverErrorCode: String? = nil
    ) {
        self.category = category
        self.serviceError = serviceError
        self.httpStatus = httpStatus
        self.serverErrorCode = serverErrorCode
    }

    public var isUserQuotaExceeded: Bool {
        serverErrorCode == "user_quota_exceeded" || category == .quota
    }

    public var isRetryable: Bool {
        switch category {
        case .dns, .connection, .timeout, .offline, .database, .model:
            return true
        case .tls, .api, .quota, .disabled, .unconfigured, .unknown:
            return serviceError == .unavailable || serviceError == .timeout || serviceError == .offline
        }
    }

    public func label(ru: Bool) -> String {
        if serverErrorCode == "user_quota_exceeded" {
            return ru ? "Дневной лимит бесплатных переводов исчерпан" : "今日免费在线翻译次数已用完（升级 Pro 可享每日 100 次）"
        }
        switch category {
        case .dns: return ru ? "Ошибка DNS" : "DNS 解析失败"
        case .connection: return ru ? "Ошибка соединения" : "连接建立失败"
        case .tls: return ru ? "Ошибка TLS / сертификата" : "TLS 安全连接失败"
        case .timeout: return ru ? "Превышено время ожидания" : "请求超时"
        case .offline: return ru ? "Нет подключения к сети" : "设备已离线"
        case .database: return ru ? "Хранилище квот D1 недоступно" : "D1 配额存储暂不可用"
        case .model: return ru ? "Модель перевода временно недоступна" : "上游翻译模型暂不可用"
        case .quota: return ru ? "Дневной лимит (429) исчерпан" : "今日额度已达上限（429）"
        case .disabled: return ru ? "Перевод временно отключён (429)" : "翻译服务暂未开启（429）"
        case .unconfigured: return ru ? "Сервер не настроен" : "服务地址未配置"
        case .api: return ru ? "Ошибка API (\(httpStatus.map(String.init) ?? "HTTP"))" : "API 响应异常（\(httpStatus.map(String.init) ?? "HTTP")）"
        case .unknown: return ru ? "Сервис недоступен" : "服务暂不可用"
        }
    }

    public static func classify(
        httpStatus: Int? = nil,
        serverErrorCode: String? = nil,
        urlErrorCode: URLError.Code? = nil
    ) -> TranslationDiagnostic {
        if let code = urlErrorCode {
            switch code {
            case .notConnectedToInternet:
                return TranslationDiagnostic(category: .offline, serviceError: .offline)
            case .timedOut:
                return TranslationDiagnostic(category: .timeout, serviceError: .timeout)
            case .cannotFindHost, .dnsLookupFailed:
                return TranslationDiagnostic(category: .dns, serviceError: .unavailable)
            case .cannotConnectToHost, .networkConnectionLost:
                return TranslationDiagnostic(category: .connection, serviceError: .unavailable)
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
                 .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid:
                return TranslationDiagnostic(category: .tls, serviceError: .unavailable)
            default:
                return TranslationDiagnostic(category: .unknown, serviceError: .unavailable)
            }
        }

        if let serverCode = serverErrorCode {
            switch serverCode {
            case "quota_store_unavailable", "quota_store_unconfigured":
                return TranslationDiagnostic(category: .database, serviceError: .unavailable, httpStatus: httpStatus, serverErrorCode: serverCode)
            case "upstream_translation_timeout":
                return TranslationDiagnostic(category: .timeout, serviceError: .timeout, httpStatus: httpStatus, serverErrorCode: serverCode)
            case "upstream_translation_failed", "empty_upstream_translation", "provider_unconfigured":
                return TranslationDiagnostic(category: .model, serviceError: .unavailable, httpStatus: httpStatus, serverErrorCode: serverCode)
            case "quota_exceeded", "user_quota_exceeded":
                return TranslationDiagnostic(category: .quota, serviceError: .quota, httpStatus: httpStatus, serverErrorCode: serverCode)
            case "translate_disabled":
                return TranslationDiagnostic(category: .disabled, serviceError: .quota, httpStatus: httpStatus, serverErrorCode: serverCode)
            default:
                break
            }
        }

        if let status = httpStatus {
            switch status {
            case 400, 413, 422:
                return TranslationDiagnostic(category: .api, serviceError: .invalidInput, httpStatus: status, serverErrorCode: serverErrorCode)
            case 401, 403:
                return TranslationDiagnostic(category: .api, serviceError: .authorization, httpStatus: status, serverErrorCode: serverErrorCode)
            case 408, 504, 524:
                return TranslationDiagnostic(category: .timeout, serviceError: .timeout, httpStatus: status, serverErrorCode: serverErrorCode)
            case 429:
                return TranslationDiagnostic(category: .quota, serviceError: .quota, httpStatus: status, serverErrorCode: serverErrorCode)
            case 502:
                return TranslationDiagnostic(category: .model, serviceError: .unavailable, httpStatus: status, serverErrorCode: serverErrorCode)
            case 500...599:
                return TranslationDiagnostic(category: .api, serviceError: .unavailable, httpStatus: status, serverErrorCode: serverErrorCode)
            default:
                return TranslationDiagnostic(category: .api, serviceError: .invalidResponse, httpStatus: status, serverErrorCode: serverErrorCode)
            }
        }

        return TranslationDiagnostic(category: .unknown, serviceError: .unavailable)
    }
}

public struct TranslationService: Sendable {
    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func translate(_ text: String, from source: Language) async throws -> Translation {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, input.unicodeScalars.count <= 300 else {
            throw ServiceError.invalidInput
        }
        let result: Translation = try await api.post(
            "translate",
            payload: Request(text: input, source: source, target: source.opposite)
        )
        guard !result.translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ServiceError.invalidResponse
        }
        return result
    }

    public func translateDetailed(
        _ text: String,
        from source: Language,
        bearerToken: String? = nil
    ) async throws -> Result<Translation, TranslationDiagnostic> {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, input.unicodeScalars.count <= 300 else {
            return .failure(TranslationDiagnostic(category: .api, serviceError: .invalidInput))
        }
        let outcome = try await api.postDataDetailed(
            "translate",
            payload: Request(text: input, source: source, target: source.opposite),
            bearerToken: bearerToken
        )
        switch outcome {
        case .success(let data):
            guard let decoded = try? JSONDecoder().decode(Translation.self, from: data),
                  !decoded.translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(TranslationDiagnostic(category: .api, serviceError: .invalidResponse))
            }
            return .success(decoded)
        case .failure(let diagnostic):
            return .failure(diagnostic)
        }
    }

    private struct Request: Encodable {
        let text: String
        let source: Language
        let target: Language
    }
}

// MARK: - X04 Translation Input Check

public enum TranslationInputCheck: Equatable, Sendable {
    case empty
    case tooLong(scalarCount: Int, limit: Int)
    case valid(trimmed: String, scalarCount: Int)

    public static let defaultLimit = 300

    public static func evaluate(_ rawText: String, limit: Int = defaultLimit) -> TranslationInputCheck {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        let count = trimmed.unicodeScalars.count
        if count > limit {
            return .tooLong(scalarCount: count, limit: limit)
        }
        return .valid(trimmed: trimmed, scalarCount: count)
    }
}

// MARK: - X05 Anonymous Request Diagnostics (Zero User Content)

public struct AnonymousRequestDiagnostic: Codable, Equatable, Sendable {
    public let correlationID: String
    public let route: String
    public let durationMs: Int
    public let httpStatus: Int?
    public let failureCategory: NetworkFailureCategory?
    public let timestampEpochSeconds: Int

    public init(
        correlationID: String = UUID().uuidString,
        route: String,
        durationMs: Int,
        httpStatus: Int? = nil,
        failureCategory: NetworkFailureCategory? = nil,
        timestampEpochSeconds: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.correlationID = correlationID
        self.route = route
        self.durationMs = max(0, durationMs)
        self.httpStatus = httpStatus
        self.failureCategory = failureCategory
        self.timestampEpochSeconds = timestampEpochSeconds
    }
}

public struct DiagnosticLatencySummary: Equatable, Sendable {
    public let count: Int
    public let minMs: Int
    public let medianMs: Int
    public let p95Ms: Int
    public let maxMs: Int

    public static func compute(samplesMs: [Int]) -> DiagnosticLatencySummary? {
        let valid = samplesMs.map { max(0, $0) }.sorted()
        guard let minVal = valid.first, let maxVal = valid.last else { return nil }
        let count = valid.count
        let median: Int
        if count % 2 == 1 {
            median = valid[count / 2]
        } else {
            median = (valid[count / 2 - 1] + valid[count / 2]) / 2
        }
        let p95Index = min(count - 1, max(0, Int(ceil(Double(count) * 0.95)) - 1))
        return DiagnosticLatencySummary(
            count: count,
            minMs: minVal,
            medianMs: median,
            p95Ms: valid[p95Index],
            maxMs: maxVal
        )
    }
}

public final class AnonymousDiagnosticsRecorder: @unchecked Sendable {
    public static let shared = AnonymousDiagnosticsRecorder()
    private let lock = NSLock()
    private let capacity: Int
    private var entries: [AnonymousRequestDiagnostic] = []

    public init(capacity: Int = 50) {
        self.capacity = max(1, capacity)
    }

    public func record(_ event: AnonymousRequestDiagnostic) {
        lock.lock()
        defer { lock.unlock() }
        entries.append(event)
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
    }

    public func snapshot() -> [AnonymousRequestDiagnostic] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll()
    }

    public func latencySummary(for route: String? = nil) -> DiagnosticLatencySummary? {
        let current = snapshot()
        let filtered = route == nil ? current : current.filter { $0.route == route }
        return DiagnosticLatencySummary.compute(samplesMs: filtered.map(\.durationMs))
    }
}
