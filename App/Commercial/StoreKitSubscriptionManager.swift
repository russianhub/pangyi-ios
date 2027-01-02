import Foundation
import StoreKit
import SwiftUI
import PangyiCore

/// Native StoreKit 2 + Cloudflare D1 cross-platform Pro membership coordinator.
/// - Works fully offline for local Apple-verified StoreKit 2 entitlements.
/// - Automatically syncs verified transactions to `/v1/billing/ios/sync` when a Pangyi account is signed in,
///   enabling instant Pro entitlement sharing across iOS and Android.
@MainActor
final class ProMembershipManager: ObservableObject {
    @Published private(set) var entitlement: UserEntitlementSnapshot
    @Published private(set) var productsByID: [String: Product] = [:]
    @Published private(set) var yearlyIntroEligible = true
    @Published private(set) var isLoadingProducts = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var isSyncingCloud = false
    @Published var statusBanner: String?
    @Published var errorMessage: String?

    private let api: APIClient
    private var localStoreKitEntitlement: UserEntitlementSnapshot?
    private var cloudEntitlement: UserEntitlementSnapshot?
    private var lastCloudToken: String?
    private var updatesTask: Task<Void, Never>?

    var isPro: Bool {
        entitlement.isActive()
    }

    init(api: APIClient) {
        self.api = api
        let cached = ProEntitlementStore.load()
        let initialCloudToken = ProEntitlementStore.cloudBearerToken(AuthSessionStore.load()?.token)
        self.lastCloudToken = initialCloudToken
        if cached.source == "app_store" {
            self.localStoreKitEntitlement = cached
            self.entitlement = cached
        } else if cached.isPro, initialCloudToken != nil {
            self.cloudEntitlement = cached
            self.entitlement = cached
        } else {
            self.entitlement = .free
            if cached.isPro {
                ProEntitlementStore.clear()
            }
        }

        #if DEBUG
        if ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] == "1" {
            return
        }
        #endif

        startTransactionListener()
    }

    deinit {
        updatesTask?.cancel()
    }

    func loadProductsIfNeeded() async {
        guard productsByID.isEmpty, !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let fetched = try await Product.products(for: ProProductID.allIdentifiers)
            var mapped: [String: Product] = [:]
            for product in fetched {
                mapped[product.id] = product
            }
            productsByID = mapped
            if let yearly = mapped[ProProductID.yearly.rawValue], let sub = yearly.subscription {
                if sub.introductoryOffer == nil {
                    yearlyIntroEligible = false
                } else {
                    yearlyIntroEligible = await sub.isEligibleForIntroOffer
                }
            }
        } catch {
            // Gracefully keep fallback pricing when running in unsigned simulator without StoreKit config
        }
    }

    func displayPrice(for sku: ProProductID, ru: Bool) -> String {
        if let product = productsByID[sku.rawValue] {
            switch sku {
            case .monthly:
                return ru ? "\(product.displayPrice) / мес" : "\(product.displayPrice) / 月"
            case .yearly:
                return ru ? "\(product.displayPrice) / год" : "\(product.displayPrice) / 年"
            case .lifetime:
                return ru ? "\(product.displayPrice) навсегда" : "\(product.displayPrice) 永久"
            }
        }
        return sku.fallbackDisplayPrice(ru: ru)
    }

    func refreshAll(bearerToken: String?) async {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] == "1" {
            return
        }
        #endif
        let cloudToken = ProEntitlementStore.cloudBearerToken(bearerToken)
        if cloudToken != lastCloudToken {
            lastCloudToken = cloudToken
            cloudEntitlement = nil
            recomputeMergedEntitlement()
        }
        await loadProductsIfNeeded()
        await refreshStoreKitEntitlements(bearerToken: cloudToken)
        if let token = cloudToken {
            await refreshFromServer(bearerToken: token)
        }
    }

    func refreshStoreKitEntitlements(bearerToken: String?) async {
        let cloudToken = ProEntitlementStore.cloudBearerToken(bearerToken)
        var bestLocal: UserEntitlementSnapshot?
        var latestSyncPayload: StoreKitSyncPayload?

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.revocationDate == nil else { continue }
            guard let sku = ProProductID(rawValue: transaction.productID) else { continue }

            let expIso = transaction.expirationDate.map(UserEntitlementSnapshot.formatISO8601)
            let purchIso = UserEntitlementSnapshot.formatISO8601(transaction.purchaseDate)
            let snap = UserEntitlementSnapshot(
                userId: nil,
                tier: "pro",
                isPro: true,
                planId: sku.planId,
                source: "app_store",
                status: "active",
                isLifetime: sku.isLifetime,
                expiresAt: expIso,
                updatedAt: UserEntitlementSnapshot.formatISO8601(Date()),
                quota: .defaultPro()
            )
            bestLocal = ProEntitlementStore.merge(localStoreKit: bestLocal, cloud: snap)

            if latestSyncPayload == nil || sku.isLifetime {
                let envString: String
                if #available(iOS 16.0, *) {
                    envString = transaction.environment == .sandbox ? "sandbox" : "production"
                } else {
                    envString = "production"
                }
                latestSyncPayload = StoreKitSyncPayload(
                    productId: transaction.productID,
                    transactionId: String(transaction.id),
                    originalTransactionId: String(transaction.originalID),
                    bundleId: transaction.appBundleID,
                    environment: envString,
                    purchasedAt: purchIso,
                    expiresAt: expIso,
                    jwsRepresentation: result.jwsRepresentation
                )
            }
        }

        localStoreKitEntitlement = bestLocal
        recomputeMergedEntitlement()

        if let payload = latestSyncPayload, let token = cloudToken, api.isConfigured {
            await syncPayloadToCloud(payload, bearerToken: token)
        }
    }

    func purchase(_ sku: ProProductID, bearerToken: String?, ru: Bool) async {
        let cloudToken = ProEntitlementStore.cloudBearerToken(bearerToken)
        errorMessage = nil
        statusBanner = nil
        isPurchasing = true
        defer { isPurchasing = false }

        if productsByID[sku.rawValue] == nil {
            await loadProductsIfNeeded()
        }
        guard let product = productsByID[sku.rawValue] else {
            errorMessage = ru
                ? "Продукт App Store недоступен в текущей неподписанной сборке. После подписи в Xcode / TestFlight покупка откроется автоматически."
                : "当前为未签名预览环境，暂未连接到 App Store 商品；完成正式签名或 TestFlight 构建后即可直接唤起苹果内购。"
            return
        }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    errorMessage = ru ? "Не удалось проверить подпись транзакции Apple." : "Apple 交易签名校验未通过，请稍后重试。"
                    return
                }
                await handleVerifiedTransaction(transaction, jws: verification.jwsRepresentation, bearerToken: cloudToken)
                await transaction.finish()
                if sku == .yearly {
                    yearlyIntroEligible = false
                }
                if cloudToken != nil {
                    statusBanner = ru ? "Pangyi Pro успешно активирован и синхронизирован!" : "旁译 Pro 已成功开通并同步至云端账号！"
                } else {
                    statusBanner = ru
                        ? "Pangyi Pro активирован! Войдите в аккаунт для синхронизации с Android."
                        : "旁译 Pro 已成功开通！登录旁译账号即可同步至 Android 设备。"
                }
            case .userCancelled:
                break
            case .pending:
                statusBanner = ru
                    ? "Покупка ожидает подтверждения (например, семейный доступ)."
                    : "购买正在等待 Apple 确认（如家长审批），完成后将自动生效。"
            @unknown default:
                break
            }
        } catch {
            errorMessage = ru
                ? "Не удалось завершить покупку: \(error.localizedDescription)"
                : "购买未完成：\(error.localizedDescription)"
        }
    }

    func restorePurchases(bearerToken: String?, ru: Bool) async {
        let cloudToken = ProEntitlementStore.cloudBearerToken(bearerToken)
        errorMessage = nil
        statusBanner = nil
        isPurchasing = true
        defer { isPurchasing = false }

        do {
            try await AppStore.sync()
        } catch {
            // Continue refreshing local entitlements + cloud state even if AppStore.sync is canceled/unavailable
        }
        await refreshStoreKitEntitlements(bearerToken: cloudToken)
        if let token = cloudToken {
            await refreshFromServer(bearerToken: token)
        }

        if isPro {
            statusBanner = ru ? "Права Pangyi Pro восстановлены." : "已成功恢复你的旁译 Pro 会员权益！"
        } else {
            statusBanner = ru
                ? "Активных покупок App Store не найдено."
                : "未检测到生效中的 App Store 购买记录。"
        }
    }

    func refreshFromServer(bearerToken: String) async {
        guard let token = ProEntitlementStore.cloudBearerToken(bearerToken), api.isConfigured else { return }
        lastCloudToken = token
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        do {
            let remote = try await api.fetchEntitlement(bearerToken: token)
            guard lastCloudToken == token else { return }
            cloudEntitlement = remote
            recomputeMergedEntitlement()
        } catch {
            // Keep offline cached entitlement for this same account when unreachable
        }
    }

    func redeemCode(_ rawCode: String, bearerToken: String?, ru: Bool) async -> Bool {
        errorMessage = nil
        statusBanner = nil
        if ProEntitlementStore.isLocalOfflineToken(bearerToken) {
            errorMessage = ru
                ? "Вы вошли в локальный офлайн-профиль. Подключитесь к сети и войдите в облачный аккаунт Pangyi для активации кода."
                : "当前为本机离线通行证模式，兑换官方 Pro 码需要先在联网状态下登录云端旁译账号。"
            return false
        }
        guard let token = ProEntitlementStore.cloudBearerToken(bearerToken) else {
            errorMessage = BillingAPIError.unauthorized.localizedMessage(ru: ru)
            return false
        }
        let normalized = ProEntitlementStore.normalizeRedeemCode(rawCode)
        guard normalized.count >= 8 else {
            errorMessage = BillingAPIError.invalidCodeFormat.localizedMessage(ru: ru)
            return false
        }
        lastCloudToken = token
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        do {
            let resp = try await api.redeemProCode(code: rawCode, platform: "ios", bearerToken: token)
            guard lastCloudToken == token else { return false }
            cloudEntitlement = resp.entitlement
            recomputeMergedEntitlement()
            statusBanner = resp.isLifetime
                ? (ru ? "Пожизненный Pangyi Pro активирован!" : "终身 Pro 会员兑换成功！")
                : (ru ? "Код активирован (+\(resp.durationDays) дн. Pro)!" : "兑换成功！已叠加 \(resp.durationDays) 天 Pro 会员。")
            return true
        } catch let err as BillingAPIError {
            errorMessage = err.localizedMessage(ru: ru)
            return false
        } catch {
            errorMessage = ru ? "Не удалось активировать код." : "兑换失败，请稍后重试。"
            return false
        }
    }

    func clearCloudOnLogout() {
        lastCloudToken = nil
        cloudEntitlement = nil
        statusBanner = nil
        errorMessage = nil
        recomputeMergedEntitlement()
    }

    // MARK: - Private Helpers

    private func startTransactionListener() {
        updatesTask = Task.detached(priority: .background) { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await self?.handleVerifiedTransaction(transaction, jws: result.jwsRepresentation, bearerToken: nil)
                await transaction.finish()
            }
        }
    }

    private func handleVerifiedTransaction(
        _ transaction: StoreKit.Transaction,
        jws: String,
        bearerToken: String?
    ) async {
        let cloudToken = ProEntitlementStore.cloudBearerToken(bearerToken)
        if transaction.revocationDate != nil {
            await refreshStoreKitEntitlements(bearerToken: cloudToken)
            return
        }
        guard let sku = ProProductID(rawValue: transaction.productID) else {
            return
        }
        let expIso = transaction.expirationDate.map(UserEntitlementSnapshot.formatISO8601)
        let purchIso = UserEntitlementSnapshot.formatISO8601(transaction.purchaseDate)
        let snap = UserEntitlementSnapshot(
            userId: nil,
            tier: "pro",
            isPro: true,
            planId: sku.planId,
            source: "app_store",
            status: "active",
            isLifetime: sku.isLifetime,
            expiresAt: expIso,
            updatedAt: UserEntitlementSnapshot.formatISO8601(Date()),
            quota: .defaultPro()
        )
        localStoreKitEntitlement = ProEntitlementStore.merge(localStoreKit: localStoreKitEntitlement, cloud: snap)
        recomputeMergedEntitlement()

        if let token = cloudToken, api.isConfigured {
            let envString: String
            if #available(iOS 16.0, *) {
                envString = transaction.environment == .sandbox ? "sandbox" : "production"
            } else {
                envString = "production"
            }
            let payload = StoreKitSyncPayload(
                productId: transaction.productID,
                transactionId: String(transaction.id),
                originalTransactionId: String(transaction.originalID),
                bundleId: transaction.appBundleID,
                environment: envString,
                purchasedAt: purchIso,
                expiresAt: expIso,
                jwsRepresentation: jws
            )
            await syncPayloadToCloud(payload, bearerToken: token)
        }
    }

    private func syncPayloadToCloud(_ payload: StoreKitSyncPayload, bearerToken: String) async {
        guard let token = ProEntitlementStore.cloudBearerToken(bearerToken) else { return }
        if lastCloudToken != token {
            lastCloudToken = token
        }
        do {
            let resp = try await api.syncStoreKitTransaction(payload, bearerToken: token)
            guard lastCloudToken == token else { return }
            cloudEntitlement = resp.entitlement
            recomputeMergedEntitlement()
        } catch {
            // Keep verified local StoreKit entitlement active offline
        }
    }

    private func recomputeMergedEntitlement() {
        let merged = ProEntitlementStore.merge(
            localStoreKit: localStoreKitEntitlement,
            cloud: cloudEntitlement
        )
        entitlement = merged
        ProEntitlementStore.save(merged)
    }
}
