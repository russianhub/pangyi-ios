import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Product SKUs & Feature Definitions

public enum ProProductID: String, CaseIterable, Codable, Sendable, Identifiable {
    case monthly = "com.russianhub.pangyi.ios.pro.monthly"
    case yearly = "com.russianhub.pangyi.ios.pro.yearly"
    case lifetime = "com.russianhub.pangyi.ios.pro.lifetime"

    public var id: String { rawValue }

    public static var allIdentifiers: [String] {
        allCases.map(\.rawValue)
    }

    public var planId: String {
        switch self {
        case .monthly: return "pro_monthly"
        case .yearly: return "pro_yearly"
        case .lifetime: return "pro_lifetime"
        }
    }

    public var isLifetime: Bool {
        self == .lifetime
    }

    public var isRecommended: Bool {
        self == .yearly
    }

    public func title(ru: Bool) -> String {
        switch self {
        case .monthly: return ru ? "Pro · 1 месяц" : "月度 Pro 会员"
        case .yearly: return ru ? "Pro · 1 год" : "年度 Pro 会员"
        case .lifetime: return ru ? "Pro · Навсегда" : "终身 Pro 买断"
        }
    }

    public func subtitle(ru: Bool, introEligible: Bool = true) -> String {
        switch self {
        case .monthly: return ru ? "Гибкая помесячная подписка" : "灵活按月订阅，随时可在 Apple 订阅管理中取消"
        case .yearly:
            if introEligible {
                return ru ? "7 дней бесплатно · экономия 53% · лучший выбор" : "折合 ¥0.19/天 · 含 7 天免费试用 · 立省 53%"
            }
            return ru ? "Экономия 53% · самый популярный выбор" : "折合 ¥0.19/天 · 立省 53% · 最受欢迎"
        case .lifetime: return ru ? "Разовая покупка навсегда" : "一次买断，永久解锁全部 Pro 权益（双端通用）"
        }
    }

    public func badge(ru: Bool) -> String? {
        switch self {
        case .monthly: return nil
        case .yearly: return ru ? "Выгодно −53%" : "最划算 · 省53%"
        case .lifetime: return ru ? "Навсегда" : "一次买断"
        }
    }

    public func fallbackDisplayPrice(ru: Bool) -> String {
        switch self {
        case .monthly: return ru ? "$2.99 / мес" : "¥12 / 月"
        case .yearly: return ru ? "$14.99 / год" : "¥68 / 年"
        case .lifetime: return ru ? "$29.99" : "¥148 永久"
        }
    }

    /// Clear, Apple Guideline 3.1.2 compliant purchase CTA button copy surfacing trial-to-paid pricing
    /// only when the user is actually eligible for the introductory offer.
    public func ctaTitle(displayPrice: String, introEligible: Bool = true, ru: Bool) -> String {
        switch self {
        case .yearly:
            if introEligible {
                return ru ? "7 дней бесплатно · далее \(displayPrice)" : "开始 7 天免费试用 · 之后 \(displayPrice)"
            }
            return ru ? "Подписаться · \(displayPrice)" : "立即订阅 · \(displayPrice)"
        case .lifetime:
            return ru ? "Купить навсегда · \(displayPrice)" : "一次买断 · \(displayPrice)"
        case .monthly:
            return ru ? "Оформить · \(displayPrice)" : "立即开通 · \(displayPrice)"
        }
    }
}

public enum ProTier: String, Codable, Sendable, Equatable {
    case free
    case pro
}

public enum ProFeature: String, CaseIterable, Codable, Sendable, Identifiable {
    case highDailyTranslate
    case crossPlatformSync
    case unlimitedQuickLookupEngines
    case advancedExamWordbooks
    case unlimitedExport
    case proArenaBadge

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .highDailyTranslate: return "character.bubble.fill"
        case .crossPlatformSync: return "arrow.triangle.2.circlepath.circle.fill"
        case .unlimitedQuickLookupEngines: return "square.grid.3x2.fill"
        case .advancedExamWordbooks: return "books.vertical.fill"
        case .unlimitedExport: return "square.and.arrow.up.fill"
        case .proArenaBadge: return "crown.fill"
        }
    }

    public func title(ru: Bool) -> String {
        switch self {
        case .highDailyTranslate:
            return ru ? "До 100 онлайн-переводов в день" : "每日在线翻译额度提升至 100 次"
        case .crossPlatformSync:
            return ru ? "Единый Pro и синхронизация iOS ⇄ Android" : "iOS & Android 跨端会员互通与 8 域云同步"
        case .unlimitedQuickLookupEngines:
            return ru ? "Безлимитные словарные и AI-движки" : "无限自定义快捷查词与 AI 助记引擎"
        case .advancedExamWordbooks:
            return ru ? "Все словари A2–B2 и экзамены ТРКИ" : "全量进阶词书与考级专题（专四/考研/ТРКИ）"
        case .unlimitedExport:
            return ru ? "Полный экспорт словаря и ошибок" : "生词本与错题本无上限导出（CSV / JSON）"
        case .proArenaBadge:
            return ru ? "Значок Pro в Транссибирском рейтинге" : "西伯利亚自习风云榜 Pro 专属特快铭牌"
        }
    }

    public func detail(ru: Bool) -> String {
        switch self {
        case .highDailyTranslate:
            return ru ? "Бесплатно 10/день, с Pro — 100/день" : "免费版每日 10 次，Pro 享 10 倍高配额优先通道"
        case .crossPlatformSync:
            return ru ? "Один аккаунт открывает Pro на обоих устройствах" : "同一旁译账号双端自动同步生词、复习与会员权益"
        case .unlimitedQuickLookupEngines:
            return ru ? "Добавляйте любые словари и AI-помощники без ограничений" : "突破免费版 2 个自定义引擎上限，自由扩展词典坞"
        case .advancedExamWordbooks:
            return ru ? "Системная подготовка к экзаменам и жизни в России" : "完整解锁留学、商务、专四/专八与 ТРКИ 考级包"
        case .unlimitedExport:
            return ru ? "Экспорт в Anki, CSV и резервные копии" : "支持全量导出至 Anki、表格与跨端本地备份"
        case .proArenaBadge:
            return ru ? "Выделяйтесь в рейтинге при открытом профиле" : "公开参与自习榜时展示专属金色列车标识"
        }
    }
}

// MARK: - Entitlement & Quota Snapshots

public struct DailyQuotaSummary: Codable, Equatable, Sendable {
    public let dayUtc: String
    public let translateUsed: Int
    public let translateLimit: Int
    public let translateRemaining: Int
    public let customEngineLimit: Int

    public init(
        dayUtc: String,
        translateUsed: Int,
        translateLimit: Int,
        translateRemaining: Int,
        customEngineLimit: Int
    ) {
        self.dayUtc = dayUtc
        self.translateUsed = translateUsed
        self.translateLimit = translateLimit
        self.translateRemaining = translateRemaining
        self.customEngineLimit = customEngineLimit
    }

    public static func defaultFree(dayUtc: String = "") -> DailyQuotaSummary {
        DailyQuotaSummary(
            dayUtc: dayUtc,
            translateUsed: 0,
            translateLimit: 10,
            translateRemaining: 10,
            customEngineLimit: 2
        )
    }

    public static func defaultPro(dayUtc: String = "") -> DailyQuotaSummary {
        DailyQuotaSummary(
            dayUtc: dayUtc,
            translateUsed: 0,
            translateLimit: 100,
            translateRemaining: 100,
            customEngineLimit: -1
        )
    }
}

public struct UserEntitlementSnapshot: Codable, Equatable, Sendable {
    public let userId: String?
    public let tier: String
    public let isPro: Bool
    public let planId: String
    public let source: String
    public let status: String
    public let isLifetime: Bool
    public let expiresAt: String?
    public let updatedAt: String
    public let quota: DailyQuotaSummary

    public init(
        userId: String?,
        tier: String,
        isPro: Bool,
        planId: String,
        source: String,
        status: String,
        isLifetime: Bool,
        expiresAt: String?,
        updatedAt: String,
        quota: DailyQuotaSummary
    ) {
        self.userId = userId
        self.tier = tier
        self.isPro = isPro
        self.planId = planId
        self.source = source
        self.status = status
        self.isLifetime = isLifetime
        self.expiresAt = expiresAt
        self.updatedAt = updatedAt
        self.quota = quota
    }

    public static let free = UserEntitlementSnapshot(
        userId: nil,
        tier: "free",
        isPro: false,
        planId: "free",
        source: "free",
        status: "inactive",
        isLifetime: false,
        expiresAt: nil,
        updatedAt: "",
        quota: .defaultFree()
    )

    public func isActive(at now: Date = Date()) -> Bool {
        guard isPro, status != "revoked" else { return false }
        if isLifetime { return true }
        guard let expiresAt, let expDate = Self.parseISO8601(expiresAt) else {
            return true
        }
        return expDate > now
    }

    public func canAddCustomEngine(currentCustomCount: Int, now: Date = Date()) -> Bool {
        if isActive(at: now) { return true }
        let limit = quota.customEngineLimit > 0 ? quota.customEngineLimit : 2
        return currentCustomCount < limit
    }

    public func remainingDays(at now: Date = Date()) -> Int? {
        guard isActive(at: now), !isLifetime,
              let expiresAt, let expDate = Self.parseISO8601(expiresAt) else {
            return nil
        }
        let seconds = expDate.timeIntervalSince(now)
        return max(0, Int(ceil(seconds / 86_400.0)))
    }

    public func formattedExpiry(ru: Bool, now: Date = Date()) -> String {
        if !isPro {
            return ru ? "Бесплатный тариф" : "当前为免费版"
        }
        if status == "revoked" {
            return ru ? "Подписка аннулирована" : "Pro 权益已撤销"
        }
        if isLifetime {
            return ru ? "Пожизненный доступ" : "永久有效（终身买断）"
        }
        guard let expiresAt, let date = Self.parseISO8601(expiresAt) else {
            return ru ? "Подписка активна" : "Pro 会员生效中"
        }
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd"
        let formatted = fmt.string(from: date)
        if date <= now {
            return ru ? "Срок Pro истёк \(formatted)" : "Pro 已于 \(formatted) 到期"
        }
        if let days = remainingDays(at: now) {
            return ru ? "Действует до \(formatted) (ост. \(days) дн.)" : "有效期至 \(formatted)（剩余 \(days) 天）"
        }
        return ru ? "Действует до \(formatted)" : "有效期至 \(formatted)"
    }

    public static func parseISO8601(_ raw: String) -> Date? {
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFrac.date(from: raw) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }

    public static func formatISO8601(_ date: Date) -> String {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime]
        return fmt.string(from: date)
    }
}

// MARK: - Billing Payloads & Responses

public struct BillingLegalLinks: Codable, Equatable, Sendable {
    public let website: String
    public let privacyPolicy: String
    public let termsOfService: String
    public let support: String

    public static let `default` = BillingLegalLinks(
        website: "https://russianhub.github.io/pangyi-ios/",
        privacyPolicy: "https://russianhub.github.io/pangyi-ios/privacy.html",
        termsOfService: "https://russianhub.github.io/pangyi-ios/terms.html",
        support: "https://russianhub.github.io/pangyi-ios/support.html"
    )

    public static let appleManageSubscriptions = "https://apps.apple.com/account/subscriptions"
}

public struct BillingCatalogResponse: Codable, Equatable, Sendable {
    public let version: Int
    public let iosBundleId: String
    public let legalLinks: BillingLegalLinks
}

public struct StoreKitSyncPayload: Encodable, Equatable, Sendable {
    public let productId: String
    public let transactionId: String
    public let originalTransactionId: String
    public let bundleId: String
    public let environment: String
    public let purchasedAt: String?
    public let expiresAt: String?
    public let jwsRepresentation: String?

    public init(
        productId: String,
        transactionId: String,
        originalTransactionId: String,
        bundleId: String = "com.russianhub.pangyi.ios",
        environment: String = "production",
        purchasedAt: String? = nil,
        expiresAt: String? = nil,
        jwsRepresentation: String? = nil
    ) {
        self.productId = productId
        self.transactionId = transactionId
        self.originalTransactionId = originalTransactionId
        self.bundleId = bundleId
        self.environment = environment
        self.purchasedAt = purchasedAt
        self.expiresAt = expiresAt
        self.jwsRepresentation = jwsRepresentation
    }
}

public struct BillingSyncResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let synced: Bool
    public let entitlement: UserEntitlementSnapshot
}

public struct RedeemCodePayload: Encodable, Equatable, Sendable {
    public let code: String
    public let platform: String

    public init(code: String, platform: String = "ios") {
        self.code = code
        self.platform = platform
    }
}

public struct RedeemCodeResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let redeemedPlanId: String
    public let durationDays: Int
    public let isLifetime: Bool
    public let entitlement: UserEntitlementSnapshot
}

public enum BillingAPIError: Error, Equatable, Sendable {
    case unauthorized
    case invalidCodeFormat
    case invalidCode
    case codeRevokedOrExpired
    case codeExhaustedOrUsed
    case transactionOwnedByAnotherAccount
    case network(ServiceError)

    public func localizedMessage(ru: Bool) -> String {
        switch self {
        case .unauthorized:
            return ru ? "Сначала войдите в аккаунт Pangyi." : "请先登录旁译账号后再执行此操作。"
        case .invalidCodeFormat:
            return ru ? "Неверный формат кода (пример: PY-XXXX-XXXX-XXXX)." : "兑换码格式不正确（示例：PY-XXXX-XXXX-XXXX）。"
        case .invalidCode:
            return ru ? "Код активации не найден. Проверьте ввод." : "兑换码不存在，请核对是否输入有误。"
        case .codeRevokedOrExpired:
            return ru ? "Срок действия этого кода истёк или он аннулирован." : "该兑换码已过期或已作废。"
        case .codeExhaustedOrUsed:
            return ru ? "Этот код уже был использован." : "该兑换码已被使用或达到兑换次数上限。"
        case .transactionOwnedByAnotherAccount:
            return ru ? "Эта покупка уже привязана к другому аккаунту Pangyi." : "该 Apple 内购交易已绑定到其他旁译账号。"
        case .network(let err):
            return err.userMessage(ru: ru)
        }
    }
}

// MARK: - Local Entitlement Store & Merger

public enum ProEntitlementStore {
    public static let storageKey = "pangyi.proEntitlement.v1"

    public static func load(from defaults: UserDefaults = .standard) -> UserEntitlementSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(UserEntitlementSnapshot.self, from: data) else {
            return .free
        }
        return decoded
    }

    public static func save(_ snapshot: UserEntitlementSnapshot, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: storageKey)
        }
    }

    public static func clear(from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    /// Returns `true` when the token belongs to a local-only offline profile (`local_offline_*`).
    public static func isLocalOfflineToken(_ raw: String?) -> Bool {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return false
        }
        return trimmed.hasPrefix("local_offline_")
    }

    /// Returns a clean Bearer token suitable for cloud billing API calls, or `nil` for guest/offline accounts.
    public static func cloudBearerToken(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.hasPrefix("local_offline_") else {
            return nil
        }
        return trimmed
    }

    private static func preprocessRedeemText(_ raw: String) -> String {
        let zeroWidthRemoved = raw
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{200C}", with: "")
            .replacingOccurrences(of: "\u{200D}", with: "")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
        var normalized = zeroWidthRemoved.precomposedStringWithCompatibilityMapping.uppercased()
        for dash in ["–", "—", "−", "‑", "﹣", "－"] {
            normalized = normalized.replacingOccurrences(of: dash, with: "-")
        }
        return normalized
    }

    /// Normalizes a user-typed redemption code (NFKC full-width -> ASCII, strips non-ASCII/symbols, uppercases).
    public static func normalizeRedeemCode(_ raw: String) -> String {
        let pre = preprocessRedeemText(raw)
        let scalars = pre.unicodeScalars.filter { scalar in
            (scalar.value >= 65 && scalar.value <= 90) || (scalar.value >= 48 && scalar.value <= 57)
        }
        return String(String.UnicodeScalarView(scalars))
    }

    /// Formats a normalized PY code into `PY-XXXX-XXXX-XXXX` groups for readable input.
    public static func formatRedeemCode(_ raw: String) -> String {
        let clean = String(normalizeRedeemCode(raw).prefix(14))
        if clean.hasPrefix("PY"), clean.count > 2 {
            let body = String(clean.dropFirst(2))
            var groups: [String] = []
            var idx = body.startIndex
            while idx < body.endIndex {
                let end = body.index(idx, offsetBy: 4, limitedBy: body.endIndex) ?? body.endIndex
                groups.append(String(body[idx..<end]))
                idx = end
            }
            return "PY-" + groups.joined(separator: "-")
        }
        return clean
    }

    /// Finds a valid `PY-XXXX-XXXX-XXXX` code inside arbitrary text (including full-width / Unicode-dash
    /// auto-delivery messages), returning `nil` when no valid code is present.
    public static func findRedeemCode(in raw: String) -> String? {
        let pre = preprocessRedeemText(raw)
        let pattern = #"(?<![A-Z0-9])PY[\s\-_]?[A-Z0-9]{4}[\s\-_]?[A-Z0-9]{4}[\s\-_]?[A-Z0-9]{4}(?![A-Z0-9])"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: pre, range: NSRange(pre.startIndex..., in: pre)),
           let range = Range(match.range, in: pre) {
            return formatRedeemCode(String(pre[range]))
        }
        return nil
    }

    /// Returns true when the input contains a complete 14-char `PY` redemption code.
    public static func isCompleteRedeemCode(_ raw: String) -> Bool {
        let clean = normalizeRedeemCode(raw)
        return clean.hasPrefix("PY") && clean.count == 14
    }

    /// Extracts a `PY-XXXX-XXXX-XXXX` code even when the user copies an entire auto-delivery message.
    public static func extractRedeemCode(from raw: String) -> String {
        findRedeemCode(in: raw) ?? formatRedeemCode(raw)
    }

    /// Merges an offline StoreKit 2 local entitlement with a cloud entitlement without ever downgrading lifetime or longer expiry.
    public static func merge(
        localStoreKit: UserEntitlementSnapshot?,
        cloud: UserEntitlementSnapshot?,
        now: Date = Date()
    ) -> UserEntitlementSnapshot {
        let localActive = localStoreKit?.isActive(at: now) == true ? localStoreKit : nil
        let cloudActive = cloud?.isActive(at: now) == true ? cloud : nil

        if let local = localActive, let remote = cloudActive {
            if local.isLifetime { return local }
            if remote.isLifetime { return remote }
            let localExp = local.expiresAt.flatMap(UserEntitlementSnapshot.parseISO8601)
            let remoteExp = remote.expiresAt.flatMap(UserEntitlementSnapshot.parseISO8601)
            if let l = localExp, let r = remoteExp {
                return l >= r ? local : remote
            }
            return remote
        }
        if let remote = cloudActive { return remote }
        if let local = localActive { return local }
        return cloud ?? localStoreKit ?? .free
    }
}

// MARK: - APIClient Billing Extensions

private struct BillingErrorEnvelope: Decodable {
    let error: String?
}

extension APIClient {
    private func postBilling<Input: Encodable, Output: Decodable>(
        _ path: String,
        payload: Input,
        bearerToken: String? = nil
    ) async throws -> Output {
        var request: URLRequest
        do {
            request = try makeRequest(path)
        } catch let err as ServiceError {
            throw BillingAPIError.network(err)
        } catch {
            throw BillingAPIError.network(.unconfigured)
        }
        request.timeoutInterval = 15
        if let token = bearerToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(payload)
        PangyiRequestSigner.sign(&request)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            if Task.isCancelled || error.code == .cancelled { throw CancellationError() }
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost:
                throw BillingAPIError.network(.offline)
            case .timedOut:
                throw BillingAPIError.network(.timeout)
            default:
                throw BillingAPIError.network(.unavailable)
            }
        }

        guard let http = response as? HTTPURLResponse else {
            throw BillingAPIError.network(.invalidResponse)
        }

        if (200...299).contains(http.statusCode) {
            guard let decoded = try? JSONDecoder().decode(Output.self, from: data) else {
                throw BillingAPIError.network(.invalidResponse)
            }
            return decoded
        }

        let serverCode = (try? JSONDecoder().decode(BillingErrorEnvelope.self, from: data))?.error ?? ""
        switch (http.statusCode, serverCode) {
        case (401, _), (403, _):
            throw BillingAPIError.unauthorized
        case (422, "invalid_redeem_code_format"):
            throw BillingAPIError.invalidCodeFormat
        case (404, "invalid_redeem_code"):
            throw BillingAPIError.invalidCode
        case (410, _):
            throw BillingAPIError.codeRevokedOrExpired
        case (409, "transaction_owned_by_another_account"):
            throw BillingAPIError.transactionOwnedByAnotherAccount
        case (409, _):
            throw BillingAPIError.codeExhaustedOrUsed
        case (429, _):
            throw BillingAPIError.network(.quota)
        default:
            throw BillingAPIError.network(.unavailable)
        }
    }

    public func fetchBillingCatalog() async throws -> BillingCatalogResponse {
        try await postBilling("billing/catalog", payload: [String: String]())
    }

    public func fetchEntitlement(bearerToken: String) async throws -> UserEntitlementSnapshot {
        try await postBilling("billing/entitlement", payload: [String: String](), bearerToken: bearerToken)
    }

    public func syncStoreKitTransaction(
        _ payload: StoreKitSyncPayload,
        bearerToken: String
    ) async throws -> BillingSyncResponse {
        try await postBilling("billing/ios/sync", payload: payload, bearerToken: bearerToken)
    }

    public func redeemProCode(
        code: String,
        platform: String = "ios",
        bearerToken: String
    ) async throws -> RedeemCodeResponse {
        try await postBilling(
            "billing/redeem",
            payload: RedeemCodePayload(code: code, platform: platform),
            bearerToken: bearerToken
        )
    }
}
