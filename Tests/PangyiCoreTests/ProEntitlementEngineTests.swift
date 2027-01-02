import XCTest
@testable import PangyiCore

final class ProEntitlementEngineTests: XCTestCase {
    func testProductIDsAndFallbackPrices() {
        XCTAssertEqual(ProProductID.allIdentifiers.count, 3)
        XCTAssertTrue(ProProductID.lifetime.isLifetime)
        XCTAssertTrue(ProProductID.yearly.isRecommended)
        XCTAssertFalse(ProProductID.monthly.isLifetime)
        XCTAssertFalse(ProProductID.yearly.fallbackDisplayPrice(ru: false).isEmpty)
        XCTAssertFalse(ProProductID.yearly.fallbackDisplayPrice(ru: true).isEmpty)
    }

    func testRedeemCodeNormalization() {
        XCTAssertEqual(ProEntitlementStore.normalizeRedeemCode(" py-ab12-cd34-ef56 "), "PYAB12CD34EF56")
        XCTAssertEqual(ProEntitlementStore.normalizeRedeemCode("PY 9999-AAAA"), "PY9999AAAA")
        // Non-ASCII letters (Chinese/Cyrillic) must never leak into normalized ASCII redeem codes
        XCTAssertEqual(ProEntitlementStore.normalizeRedeemCode("卡密：ＰＹ—ＡＢ１２—ＣＤ３４—ＥＦ５６"), "PYAB12CD34EF56")
        XCTAssertEqual(ProEntitlementStore.normalizeRedeemCode("Код Привет PY-AB12-CD34-EF56"), "PYAB12CD34EF56")

        let deliveryMsg = "感谢购买旁译俄语！【兑换码】：py-ab12-cd34-ef56 请打开App激活"
        XCTAssertEqual(ProEntitlementStore.extractRedeemCode(from: deliveryMsg), "PY-AB12-CD34-EF56")
        XCTAssertEqual(ProEntitlementStore.extractRedeemCode(from: "pyab12cd34ef56"), "PY-AB12-CD34-EF56")
        XCTAssertEqual(ProEntitlementStore.findRedeemCode(in: "ID:PY-AB12-CD34-EF56"), "PY-AB12-CD34-EF56")
        XCTAssertEqual(ProEntitlementStore.findRedeemCode(in: "卡密：ＰＹ—ＡＢ１２–ＣＤ３４\u{200B}－ＥＦ５６"), "PY-AB12-CD34-EF56")
        XCTAssertNil(ProEntitlementStore.findRedeemCode(in: "Hello World 2027 without a code"))
        XCTAssertTrue(ProEntitlementStore.isCompleteRedeemCode("PY-AB12-CD34-EF56"))
        XCTAssertFalse(ProEntitlementStore.isCompleteRedeemCode("PY-AB12"))

        XCTAssertTrue(ProProductID.yearly.ctaTitle(displayPrice: "¥68 / 年", ru: false).contains("7 天免费试用"))
        XCTAssertFalse(ProProductID.yearly.ctaTitle(displayPrice: "¥68 / 年", introEligible: false, ru: false).contains("免费试用"))
        XCTAssertFalse(ProProductID.yearly.subtitle(ru: false, introEligible: false).contains("免费试用"))
        XCTAssertTrue(ProProductID.lifetime.ctaTitle(displayPrice: "¥148 永久", ru: false).contains("一次买断"))
    }

    func testEntitlementExpirationAndCustomEngineGate() {
        let now = Date()
        let futureIso = UserEntitlementSnapshot.formatISO8601(now.addingTimeInterval(86400 * 30))
        let pastIso = UserEntitlementSnapshot.formatISO8601(now.addingTimeInterval(-3600))

        let freeSnap = UserEntitlementSnapshot.free
        XCTAssertFalse(freeSnap.isActive(at: now))
        XCTAssertNil(freeSnap.remainingDays(at: now))
        XCTAssertTrue(freeSnap.canAddCustomEngine(currentCustomCount: 0, now: now))
        XCTAssertTrue(freeSnap.canAddCustomEngine(currentCustomCount: 1, now: now))
        XCTAssertFalse(freeSnap.canAddCustomEngine(currentCustomCount: 2, now: now))

        let activePro = UserEntitlementSnapshot(
            userId: "u1",
            tier: "pro",
            isPro: true,
            planId: "pro_yearly",
            source: "app_store",
            status: "active",
            isLifetime: false,
            expiresAt: futureIso,
            updatedAt: futureIso,
            quota: .defaultPro()
        )
        XCTAssertTrue(activePro.isActive(at: now))
        XCTAssertEqual(activePro.remainingDays(at: now), 30)
        XCTAssertTrue(activePro.formattedExpiry(ru: false, now: now).contains("剩余 30 天"))
        XCTAssertTrue(activePro.canAddCustomEngine(currentCustomCount: 20, now: now))

        let expiredPro = UserEntitlementSnapshot(
            userId: "u1",
            tier: "pro",
            isPro: true,
            planId: "pro_monthly",
            source: "app_store",
            status: "active",
            isLifetime: false,
            expiresAt: pastIso,
            updatedAt: pastIso,
            quota: .defaultFree()
        )
        XCTAssertFalse(expiredPro.isActive(at: now))
        XCTAssertNil(expiredPro.remainingDays(at: now))
        XCTAssertTrue(expiredPro.formattedExpiry(ru: false, now: now).contains("到期"))
        XCTAssertTrue(expiredPro.formattedExpiry(ru: true, now: now).contains("истёк"))

        let revokedPro = UserEntitlementSnapshot(
            userId: "u1",
            tier: "pro",
            isPro: true,
            planId: "pro_yearly",
            source: "app_store",
            status: "revoked",
            isLifetime: false,
            expiresAt: futureIso,
            updatedAt: futureIso,
            quota: .defaultFree()
        )
        XCTAssertFalse(revokedPro.isActive(at: now))
        XCTAssertTrue(revokedPro.formattedExpiry(ru: false, now: now).contains("撤销"))
    }

    func testMergePreservesLifetimeAndLongerExpiry() {
        let now = Date()
        let shortIso = UserEntitlementSnapshot.formatISO8601(now.addingTimeInterval(86400 * 10))
        let longIso = UserEntitlementSnapshot.formatISO8601(now.addingTimeInterval(86400 * 180))

        let shortSnap = UserEntitlementSnapshot(
            userId: "u1", tier: "pro", isPro: true, planId: "pro_monthly", source: "app_store",
            status: "active", isLifetime: false, expiresAt: shortIso, updatedAt: shortIso, quota: .defaultPro()
        )
        let longSnap = UserEntitlementSnapshot(
            userId: "u1", tier: "pro", isPro: true, planId: "pro_365d", source: "redeem_code",
            status: "active", isLifetime: false, expiresAt: longIso, updatedAt: longIso, quota: .defaultPro()
        )
        let lifetimeSnap = UserEntitlementSnapshot(
            userId: "u1", tier: "pro", isPro: true, planId: "pro_lifetime", source: "app_store",
            status: "active", isLifetime: true, expiresAt: nil, updatedAt: shortIso, quota: .defaultPro()
        )

        let merged1 = ProEntitlementStore.merge(localStoreKit: shortSnap, cloud: longSnap, now: now)
        XCTAssertEqual(merged1.planId, "pro_365d")

        let merged2 = ProEntitlementStore.merge(localStoreKit: lifetimeSnap, cloud: longSnap, now: now)
        XCTAssertTrue(merged2.isLifetime)
    }

    func testPersistenceRoundTrip() {
        let suite = "ProEntitlementEngineTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let snap = UserEntitlementSnapshot(
            userId: "u9", tier: "pro", isPro: true, planId: "pro_lifetime", source: "redeem_code",
            status: "active", isLifetime: true, expiresAt: nil, updatedAt: "2026-12-24T00:00:00Z",
            quota: .defaultPro(dayUtc: "2026-12-24")
        )
        ProEntitlementStore.save(snap, to: defaults)
        XCTAssertEqual(ProEntitlementStore.load(from: defaults), snap)
        ProEntitlementStore.clear(from: defaults)
        XCTAssertEqual(ProEntitlementStore.load(from: defaults), .free)
    }

    func testCloudBearerTokenFiltersOfflineAndBlankTokens() {
        XCTAssertNil(ProEntitlementStore.cloudBearerToken(nil))
        XCTAssertNil(ProEntitlementStore.cloudBearerToken(""))
        XCTAssertNil(ProEntitlementStore.cloudBearerToken("   \n "))
        XCTAssertNil(ProEntitlementStore.cloudBearerToken("local_offline_local_u_abc123"))
        XCTAssertTrue(ProEntitlementStore.isLocalOfflineToken("local_offline_local_u_abc123"))
        XCTAssertFalse(ProEntitlementStore.isLocalOfflineToken("py_live_token_123"))
        XCTAssertEqual(ProEntitlementStore.cloudBearerToken("  py_live_token_123  "), "py_live_token_123")
    }
}
