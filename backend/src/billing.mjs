/**
 * Pangyi Cross-Platform Commercialization & Entitlement Engine
 *
 * Handles:
 * - GET/POST /v1/billing/catalog              (SKU catalog, pricing metadata, Free vs Pro quotas)
 * - GET/POST /v1/billing/entitlement          (Current user's unified iOS+Android Pro entitlement & daily quota)
 * - POST     /v1/billing/ios/sync             (Sync verified iOS StoreKit 2 transactions -> cross-platform Pro)
 * - POST     /v1/billing/redeem               (Activate Android/CN redemption codes PY-XXXX-XXXX-XXXX)
 * - GET/POST /v1/billing/admin/stats          (Admin-secret guarded live KPI & translation cache metrics)
 * - GET      /v1/billing/admin/codes          (Admin-secret guarded batch/status code metadata inspector)
 * - POST     /v1/billing/admin/codes/generate (Admin-secret guarded batch code generator)
 * - POST     /v1/billing/admin/codes/revoke   (Admin-secret guarded single code or batch revocation)
 * - POST     /v1/billing/admin/grant          (Admin-secret guarded direct Pro grant/extension for KOL & support)
 *
 * Also exports per-user tiered quota helpers used by `/v1/translate`.
 */

import { verifyJwt } from "./auth_arena.mjs";
import { verifyAppleStoreKitJws } from "./apple_jws.mjs";

export const IOS_BUNDLE_ID = "com.russianhub.pangyi.ios";

export const IOS_PRODUCT_PLANS = {
  "com.russianhub.pangyi.ios.pro.monthly": {
    productId: "com.russianhub.pangyi.ios.pro.monthly",
    planId: "pro_monthly",
    type: "auto_renewable",
    durationDays: 31,
    isLifetime: false,
    priceCny: 12,
    priceUsd: 2.99,
    titleZh: "月度 Pro 会员",
    titleRu: "Pro на 1 месяц",
    badgeZh: "灵活按月",
    badgeRu: "Гибко"
  },
  "com.russianhub.pangyi.ios.pro.yearly": {
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    planId: "pro_yearly",
    type: "auto_renewable",
    durationDays: 366,
    isLifetime: false,
    priceCny: 68,
    priceUsd: 14.99,
    titleZh: "年度 Pro 会员",
    titleRu: "Pro на 1 год",
    badgeZh: "最划算 · 省53%",
    badgeRu: "Выгодно −53%"
  },
  "com.russianhub.pangyi.ios.pro.lifetime": {
    productId: "com.russianhub.pangyi.ios.pro.lifetime",
    planId: "pro_lifetime",
    type: "non_consumable",
    durationDays: 0,
    isLifetime: true,
    priceCny: 148,
    priceUsd: 29.99,
    titleZh: "终身 Pro 买断",
    titleRu: "Pro навсегда",
    badgeZh: "一次买断 · 永久有效",
    badgeRu: "Навсегда"
  }
};

export const REDEEM_PLAN_SPECS = {
  pro_7d: { planId: "pro_7d", durationDays: 7, isLifetime: false, priceCny: 0, titleZh: "7 天体验卡", titleRu: "Пробный Pro (7 дн.)" },
  pro_30d: { planId: "pro_30d", durationDays: 30, isLifetime: false, priceCny: 12, titleZh: "30 天月卡", titleRu: "Pro на 30 дней" },
  pro_90d: { planId: "pro_90d", durationDays: 90, isLifetime: false, priceCny: 28, titleZh: "90 天考前季卡", titleRu: "Pro на 90 дней" },
  pro_365d: { planId: "pro_365d", durationDays: 365, isLifetime: false, priceCny: 68, titleZh: "365 天年度卡", titleRu: "Pro на 365 дней" },
  pro_lifetime: { planId: "pro_lifetime", durationDays: 0, isLifetime: true, priceCny: 148, titleZh: "终身永久卡", titleRu: "Pro навсегда" }
};

export const DEFAULT_FREE_DAILY_TRANSLATE_LIMIT = 10;
export const DEFAULT_PRO_DAILY_TRANSLATE_LIMIT = 100;
export const FREE_MAX_CUSTOM_ENGINES = 2;

const CODE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"; // Crockford-like unambiguous charset (no 0/O/1/I)

function toHex(bytes) {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

export async function sha256Hex(text) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return toHex(new Uint8Array(digest));
}

export function normalizeRedeemCode(raw) {
  if (typeof raw !== "string") return "";
  return raw.toUpperCase().replace(/[^A-Z0-9]/g, "");
}

export function formatRedeemCode(canonical) {
  const clean = normalizeRedeemCode(canonical);
  if (clean.length === 14 && clean.startsWith("PY")) {
    return `${clean.slice(0, 2)}-${clean.slice(2, 6)}-${clean.slice(6, 10)}-${clean.slice(10, 14)}`;
  }
  return clean;
}

export function generateFormattedRedeemCode() {
  const bytes = new Uint8Array(12);
  crypto.getRandomValues(bytes);
  let body = "";
  for (let i = 0; i < 12; i++) {
    body += CODE_ALPHABET[bytes[i] % CODE_ALPHABET.length];
  }
  return `PY-${body.slice(0, 4)}-${body.slice(4, 8)}-${body.slice(8, 12)}`;
}

function todayUTC() {
  return new Date().toISOString().slice(0, 10);
}

function getTierTranslateLimit(tier, env = {}) {
  const rawFree = Number(env?.FREE_DAILY_TRANSLATE_LIMIT);
  const rawPro = Number(env?.PRO_DAILY_TRANSLATE_LIMIT);
  const freeLimit = Number.isFinite(rawFree) && rawFree >= 0 ? Math.floor(rawFree) : DEFAULT_FREE_DAILY_TRANSLATE_LIMIT;
  const proLimit = Number.isFinite(rawPro) && rawPro >= 0 ? Math.floor(rawPro) : DEFAULT_PRO_DAILY_TRANSLATE_LIMIT;
  return tier === "pro" ? proLimit : freeLimit;
}

function decodeBase64UrlJson(segment) {
  const padded = segment.replace(/-/g, "+").replace(/_/g, "/") + "=".repeat((4 - (segment.length % 4)) % 4);
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return JSON.parse(new TextDecoder().decode(bytes));
}

function parseIsoMs(iso) {
  if (typeof iso !== "string" || !iso.trim()) return null;
  const ms = Date.parse(iso);
  return Number.isFinite(ms) ? ms : null;
}

function normalizePlatform(raw) {
  const v = typeof raw === "string" ? raw.trim().toLowerCase() : "";
  if (v === "ios" || v === "android" || v === "web") return v;
  return "unknown";
}

function timingSafeStringEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string") return false;
  const ab = new TextEncoder().encode(a);
  const bb = new TextEncoder().encode(b);
  if (ab.length !== bb.length) return false;
  let diff = 0;
  for (let i = 0; i < ab.length; i++) diff |= ab[i] ^ bb[i];
  return diff === 0;
}

export async function resolveAuthenticatedUser(request, env) {
  const header = request.headers.get("authorization") || "";
  if (!header.toLowerCase().startsWith("bearer ")) return null;
  const token = header.slice(7).trim();
  if (!token || token.length < 16 || !env?.DB) return null;

  const nowIso = new Date().toISOString();
  // 1. Opaque session token (`/v1/auth/*`)
  try {
    const row = await env.DB.prepare(
      `SELECT u.id, u.username, u.display_name, u.platform
         FROM sessions s
         JOIN users u ON u.id = s.user_id
        WHERE s.token = ?1 AND s.expires_at > ?2
        LIMIT 1`
    ).bind(token, nowIso).first();
    if (row?.id) {
      return { id: row.id, username: row.username, displayName: row.display_name, platform: row.platform };
    }
  } catch {
    // Fall through to JWT
  }

  // 2. Arena HS256 JWT (`/v1/arena/*`)
  const jwt = await verifyJwt(token, env);
  if (jwt?.sub) {
    try {
      const userRow = await env.DB.prepare(
        `SELECT id, username, display_name, platform FROM users WHERE id = ?1 LIMIT 1`
      ).bind(jwt.sub).first();
      if (userRow?.id) {
        return {
          id: userRow.id,
          username: userRow.username,
          displayName: userRow.display_name,
          platform: jwt.platform || userRow.platform || "unknown"
        };
      }
    } catch {
      return null;
    }
  }
  return null;
}

export async function getUserEntitlement(db, userId, env = {}) {
  const nowMs = Date.now();
  const day = todayUTC();

  let row = null;
  try {
    row = await db.prepare(
      `SELECT user_id, tier, plan_id, source, status, is_lifetime, expires_at, original_transaction_id, latest_transaction_id, updated_at
         FROM user_entitlements
        WHERE user_id = ?1
        LIMIT 1`
    ).bind(userId).first();
  } catch {
    row = null;
  }

  let translateUsed = 0;
  try {
    const usageRow = await db.prepare(
      `SELECT count FROM user_daily_usage WHERE user_id = ?1 AND day_utc = ?2 AND endpoint = 'translate' LIMIT 1`
    ).bind(userId, day).first();
    translateUsed = Number(usageRow?.count || 0);
  } catch {
    translateUsed = 0;
  }

  let isPro = false;
  let status = "inactive";
  let isLifetime = false;
  let expiresAt = null;
  let planId = "free";
  let source = "free";
  let updatedAt = new Date(nowMs).toISOString();

  if (row) {
    updatedAt = row.updated_at || updatedAt;
    isLifetime = Number(row.is_lifetime || 0) === 1;
    expiresAt = row.expires_at || null;
    planId = row.plan_id || "free";
    source = row.source || "free";
    if (isLifetime && row.status !== "revoked") {
      isPro = true;
      status = "active";
    } else if (row.tier === "pro" && row.status !== "revoked") {
      const expMs = parseIsoMs(expiresAt);
      if (expMs !== null && expMs > nowMs) {
        isPro = true;
        status = "active";
      } else {
        isPro = false;
        status = "expired";
      }
    }
  }

  const effectiveTier = isPro ? "pro" : "free";
  const translateLimit = getTierTranslateLimit(effectiveTier, env);
  const translateRemaining = Math.max(0, translateLimit - translateUsed);

  return {
    userId,
    tier: effectiveTier,
    isPro,
    planId: isPro ? planId : "free",
    source: isPro ? source : "free",
    status,
    isLifetime: isPro && isLifetime,
    expiresAt: isPro && !isLifetime ? expiresAt : (status === "expired" ? expiresAt : null),
    updatedAt,
    quota: {
      dayUtc: day,
      translateUsed,
      translateLimit,
      translateRemaining,
      customEngineLimit: isPro ? -1 : FREE_MAX_CUSTOM_ENGINES
    }
  };
}

/**
 * Checks and atomically consumes per-user daily translation quota for authenticated requests.
 * Returns null if request is unauthenticated or billing tables are absent in minimal test fixtures.
 */
export async function checkAndConsumeUserTranslateQuota(request, env) {
  if (!env?.DB) return null;
  const user = await resolveAuthenticatedUser(request, env);
  if (!user) return null;

  const entitlement = await getUserEntitlement(env.DB, user.id, env);
  const limit = entitlement.quota.translateLimit;
  const day = entitlement.quota.dayUtc;

  if (limit <= 0) {
    return {
      allowed: false,
      tier: entitlement.tier,
      used: entitlement.quota.translateUsed,
      limit,
      remaining: 0,
      upgradeRequired: !entitlement.isPro
    };
  }

  try {
    const updated = await env.DB.prepare(
      `INSERT INTO user_daily_usage (user_id, day_utc, endpoint, count) VALUES (?1, ?2, 'translate', 1)
       ON CONFLICT(user_id, day_utc, endpoint) DO UPDATE SET count = count + 1 WHERE count < ?3`
    ).bind(user.id, day, limit).run();

    if (updated?.meta?.changes === 1) {
      const newUsed = entitlement.quota.translateUsed + 1;
      return {
        allowed: true,
        tier: entitlement.tier,
        used: newUsed,
        limit,
        remaining: Math.max(0, limit - newUsed),
        upgradeRequired: false
      };
    }
    return {
      allowed: false,
      tier: entitlement.tier,
      used: Math.max(entitlement.quota.translateUsed, limit),
      limit,
      remaining: 0,
      upgradeRequired: !entitlement.isPro
    };
  } catch {
    // Graceful fallback if user_daily_usage table is not present in legacy test fixture
    return null;
  }
}

export function buildBillingCatalog(env = {}) {
  const freeDailyTranslate = getTierTranslateLimit("free", env);
  const proDailyTranslate = getTierTranslateLimit("pro", env);
  return {
    version: 1,
    currencyDefaults: { cn: "CNY", global: "USD" },
    iosBundleId: IOS_BUNDLE_ID,
    quotas: {
      freeDailyTranslate,
      proDailyTranslate,
      freeMaxCustomEngines: FREE_MAX_CUSTOM_ENGINES,
      proMaxCustomEngines: -1
    },
    iosProducts: Object.values(IOS_PRODUCT_PLANS),
    redeemPlans: Object.values(REDEEM_PLAN_SPECS),
    legalLinks: {
      website: "https://russianhub.github.io/pangyi-ios/",
      privacyPolicy: "https://russianhub.github.io/pangyi-ios/privacy.html",
      termsOfService: "https://russianhub.github.io/pangyi-ios/terms.html",
      support: "https://russianhub.github.io/pangyi-ios/support.html"
    },
    proBenefits: [
      { id: "translate_quota", titleZh: `每日在线翻译提升至 ${proDailyTranslate} 次`, titleRu: `До ${proDailyTranslate} онлайн-переводов в день` },
      { id: "cross_platform_sync", titleZh: "iOS & Android 8 域云同步与跨端会员互通", titleRu: "Синхронизация и единый Pro на iOS и Android" },
      { id: "unlimited_engines", titleZh: "无限自定义查词与 AI 助记引擎", titleRu: "Безлимитные словарные и AI-движки" },
      { id: "advanced_wordbooks", titleZh: "全量进阶词书与考级专题（专四/考研/ТРКИ）", titleRu: "Все уровни словарей и экзамены ТРКИ" },
      { id: "unlimited_export", titleZh: "生词本 / 错题本无上限导出（CSV/JSON/Anki）", titleRu: "Полный экспорт словаря и ошибок" }
    ]
  };
}

export function isBillingRoute(pathname) {
  return pathname.startsWith("/v1/billing/");
}

export async function handleBillingRequest(request, env, url, readJSONBodySafe, jsonResponse) {
  if (!isBillingRoute(url.pathname)) return null;

  const noCacheHeaders = { "Cache-Control": "no-store, private" };

  // 1. GET or POST /v1/billing/catalog
  if (url.pathname === "/v1/billing/catalog" && (request.method === "GET" || request.method === "POST")) {
    return jsonResponse(200, buildBillingCatalog(env), { "Cache-Control": "public, max-age=300" });
  }

  if (!env?.DB) {
    return jsonResponse(503, { error: "database_unavailable" }, noCacheHeaders);
  }

  const verifyBillingAdmin = () => {
    const configuredSecret = String(env.BILLING_ADMIN_SECRET || "").trim();
    if (!configuredSecret) {
      return jsonResponse(503, { error: "admin_billing_unconfigured" }, noCacheHeaders);
    }
    const providedSecret = request.headers.get("x-billing-admin-secret") || "";
    if (!timingSafeStringEqual(providedSecret, configuredSecret)) {
      return jsonResponse(401, { error: "unauthorized" }, noCacheHeaders);
    }
    return null;
  };

  // 2. GET or POST /v1/billing/entitlement
  if (url.pathname === "/v1/billing/entitlement" && (request.method === "GET" || request.method === "POST")) {
    const user = await resolveAuthenticatedUser(request, env);
    if (!user) return jsonResponse(401, { error: "unauthorized" }, noCacheHeaders);
    const entitlement = await getUserEntitlement(env.DB, user.id, env);
    return jsonResponse(200, entitlement, noCacheHeaders);
  }

  // 2b. GET or POST /v1/billing/admin/stats — Live operator KPI snapshot
  if (url.pathname === "/v1/billing/admin/stats" && (request.method === "GET" || request.method === "POST")) {
    const authErr = verifyBillingAdmin();
    if (authErr) return authErr;

    const nowIso = new Date().toISOString();
    const day = todayUTC();

    const totalUsersRow = await env.DB.prepare(`SELECT COUNT(*) AS cnt FROM users`).first();
    const proSummaryRow = await env.DB.prepare(
      `SELECT
         COUNT(*) AS active_pro,
         COALESCE(SUM(CASE WHEN is_lifetime = 1 THEN 1 ELSE 0 END), 0) AS lifetime_pro,
         COALESCE(SUM(CASE WHEN source = 'app_store' THEN 1 ELSE 0 END), 0) AS app_store_pro,
         COALESCE(SUM(CASE WHEN source = 'redeem_code' THEN 1 ELSE 0 END), 0) AS redeem_pro,
         COALESCE(SUM(CASE WHEN source = 'admin_grant' THEN 1 ELSE 0 END), 0) AS admin_grant_pro
       FROM user_entitlements
       WHERE tier = 'pro' AND status = 'active' AND (is_lifetime = 1 OR expires_at > ?1)`
    ).bind(nowIso).first();

    const codeSummaryRow = await env.DB.prepare(
      `SELECT
         COUNT(*) AS total_codes,
         COALESCE(SUM(CASE WHEN revoked = 1 THEN 1 ELSE 0 END), 0) AS revoked_codes,
         COALESCE(SUM(max_uses), 0) AS total_capacity,
         COALESCE(SUM(used_count), 0) AS total_redeemed
       FROM redeem_codes`
    ).first();

    const batchRowsRes = await env.DB.prepare(
      `SELECT
         batch_name,
         plan_id,
         COUNT(*) AS code_count,
         COALESCE(SUM(used_count), 0) AS used_sum,
         COALESCE(SUM(max_uses), 0) AS capacity_sum,
         COALESCE(SUM(CASE WHEN revoked = 1 THEN 1 ELSE 0 END), 0) AS revoked_count
       FROM redeem_codes
       GROUP BY batch_name, plan_id
       ORDER BY MAX(created_at) DESC
       LIMIT 20`
    ).all();

    const globalTranslateRow = await env.DB.prepare(
      `SELECT COALESCE(count, 0) AS cnt FROM daily_usage WHERE day_utc = ?1 AND endpoint = 'translate' LIMIT 1`
    ).bind(day).first();

    const userTranslateRow = await env.DB.prepare(
      `SELECT COUNT(*) AS active_users, COALESCE(SUM(count), 0) AS total_calls
       FROM user_daily_usage
       WHERE day_utc = ?1 AND endpoint = 'translate'`
    ).bind(day).first();

    let cacheEntries = 0;
    let cacheTotalHits = 0;
    try {
      const cacheRow = await env.DB.prepare(
        `SELECT COUNT(*) AS entries, COALESCE(SUM(hit_count), 0) AS total_hits FROM translation_cache`
      ).first();
      cacheEntries = Number(cacheRow?.entries || 0);
      cacheTotalHits = Number(cacheRow?.total_hits || 0);
    } catch {
      // Ignore if translation_cache is absent in older fixtures
    }

    const totalUsers = Number(totalUsersRow?.cnt || 0);
    const activePro = Number(proSummaryRow?.active_pro || 0);

    return jsonResponse(200, {
      ok: true,
      generatedAt: nowIso,
      dayUtc: day,
      users: {
        total: totalUsers,
        activePro,
        lifetimePro: Number(proSummaryRow?.lifetime_pro || 0),
        freeUsers: Math.max(0, totalUsers - activePro),
        conversionRatePct: totalUsers > 0 ? Number(((activePro / totalUsers) * 100).toFixed(2)) : 0,
        proBySource: {
          appStore: Number(proSummaryRow?.app_store_pro || 0),
          redeemCode: Number(proSummaryRow?.redeem_pro || 0),
          adminGrant: Number(proSummaryRow?.admin_grant_pro || 0)
        }
      },
      redeemCodes: {
        totalCodes: Number(codeSummaryRow?.total_codes || 0),
        revokedCodes: Number(codeSummaryRow?.revoked_codes || 0),
        totalCapacity: Number(codeSummaryRow?.total_capacity || 0),
        totalRedeemed: Number(codeSummaryRow?.total_redeemed || 0),
        batches: (batchRowsRes?.results || []).map((row) => ({
          batchName: row.batch_name || "",
          planId: row.plan_id || "",
          codeCount: Number(row.code_count || 0),
          usedCount: Number(row.used_sum || 0),
          capacity: Number(row.capacity_sum || 0),
          revokedCount: Number(row.revoked_count || 0)
        }))
      },
      todayTranslate: {
        dayUtc: day,
        globalCalls: Number(globalTranslateRow?.cnt || 0),
        authenticatedUsers: Number(userTranslateRow?.active_users || 0),
        authenticatedCalls: Number(userTranslateRow?.total_calls || 0)
      },
      translationCache: {
        cachedEntries: cacheEntries,
        totalHits: cacheTotalHits,
        savedAiCalls: Math.max(0, cacheTotalHits - cacheEntries)
      }
    }, noCacheHeaders);
  }

  // 2c. GET /v1/billing/admin/codes — Inspect issued code metadata by batch/status (never returns plaintext or hash)
  if (url.pathname === "/v1/billing/admin/codes" && request.method === "GET") {
    const authErr = verifyBillingAdmin();
    if (authErr) return authErr;

    const batchFilter = (url.searchParams.get("batch") || "").trim().slice(0, 64);
    const statusFilter = (url.searchParams.get("status") || "all").trim().toLowerCase();
    const limit = Math.max(1, Math.min(100, Math.floor(Number(url.searchParams.get("limit")) || 50)));

    const whereClauses = [];
    const binds = [];
    if (batchFilter) {
      whereClauses.push(`batch_name = ?${binds.length + 1}`);
      binds.push(batchFilter);
    }
    if (statusFilter === "active") {
      whereClauses.push("revoked = 0 AND used_count < max_uses");
    } else if (statusFilter === "exhausted") {
      whereClauses.push("revoked = 0 AND used_count >= max_uses");
    } else if (statusFilter === "revoked") {
      whereClauses.push("revoked = 1");
    }

    const whereSql = whereClauses.length ? `WHERE ${whereClauses.join(" AND ")}` : "";
    const limitParamIdx = binds.length + 1;
    binds.push(limit);

    const rowsRes = await env.DB.prepare(
      `SELECT code_prefix, plan_id, duration_days, is_lifetime, batch_name,
              max_uses, used_count, expires_at, revoked, created_at
         FROM redeem_codes
         ${whereSql}
        ORDER BY created_at DESC
        LIMIT ?${limitParamIdx}`
    ).bind(...binds).all();

    const codes = (rowsRes?.results || []).map((row) => {
      const maxUses = Number(row.max_uses || 1);
      const usedCount = Number(row.used_count || 0);
      return {
        codePrefix: row.code_prefix || "",
        planId: row.plan_id || "",
        durationDays: Number(row.duration_days || 0),
        isLifetime: Number(row.is_lifetime || 0) === 1,
        batchName: row.batch_name || "",
        maxUses,
        usedCount,
        remainingUses: Math.max(0, maxUses - usedCount),
        expiresAt: row.expires_at || null,
        revoked: Number(row.revoked || 0) === 1,
        createdAt: row.created_at || null
      };
    });

    return jsonResponse(200, {
      ok: true,
      filters: {
        batch: batchFilter || null,
        status: statusFilter,
        limit
      },
      count: codes.length,
      codes
    }, noCacheHeaders);
  }

  // Remaining routes require POST JSON
  if (request.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" }, noCacheHeaders);
  }

  const parsed = await readJSONBodySafe(request);
  if (parsed.error) {
    return jsonResponse(parsed.error, { error: parsed.error === 413 ? "payload_too_large" : "invalid_json" }, noCacheHeaders);
  }
  const payload = parsed.body;

  // 3. POST /v1/billing/ios/sync — StoreKit 2 verified transaction sync
  if (url.pathname === "/v1/billing/ios/sync") {
    const user = await resolveAuthenticatedUser(request, env);
    if (!user) return jsonResponse(401, { error: "unauthorized" }, noCacheHeaders);

    const reqProductId = typeof payload.productId === "string" ? payload.productId.trim() : "";
    const reqTransactionId = typeof payload.transactionId === "string" ? payload.transactionId.trim() : "";
    const reqOriginalTransactionId = typeof payload.originalTransactionId === "string" && payload.originalTransactionId.trim()
      ? payload.originalTransactionId.trim()
      : "";
    const bundleId = typeof payload.bundleId === "string" ? payload.bundleId.trim() : IOS_BUNDLE_ID;
    const environment = typeof payload.environment === "string" ? payload.environment.trim().toLowerCase() : "production";
    const jws = typeof payload.jwsRepresentation === "string" ? payload.jwsRepresentation.trim() : "";

    const plan = IOS_PRODUCT_PLANS[reqProductId];
    if (!plan) {
      return jsonResponse(422, { error: "invalid_product_id" }, noCacheHeaders);
    }
    if (!reqTransactionId || reqTransactionId.length > 128) {
      return jsonResponse(422, { error: "invalid_transaction_id" }, noCacheHeaders);
    }
    if (bundleId !== IOS_BUNDLE_ID) {
      return jsonResponse(422, { error: "invalid_bundle_id" }, noCacheHeaders);
    }

    const isProductionEnv = String(env.ENVIRONMENT || "").toLowerCase() === "production";
    const allowUnsignedNonProd =
      env.ALLOW_UNSIGNED_IOS_SYNC === "true" && !isProductionEnv;

    let jwsSha256 = null;
    let verifiedClaims = null;
    let verifiedEnvironment = environment === "sandbox" ? "sandbox" : "production";
    let productId = reqProductId;
    let transactionId = reqTransactionId;
    let originalTransactionId = reqOriginalTransactionId || reqTransactionId;

    if (!jws) {
      if (!allowUnsignedNonProd) {
        return jsonResponse(422, { error: "missing_jws_representation" }, noCacheHeaders);
      }
    } else {
      const check = await verifyAppleStoreKitJws(jws, {
        expectedProductId: reqProductId,
        expectedBundleId: IOS_BUNDLE_ID,
        expectedTransactionId: reqTransactionId,
        env
      });
      if (!check.ok) {
        return jsonResponse(check.status, { error: check.error }, noCacheHeaders);
      }
      jwsSha256 = check.jwsSha256;
      verifiedClaims = check.claims;
      verifiedEnvironment = check.verifiedEnvironment;

      // Reject Sandbox transactions when running in production
      if (isProductionEnv && verifiedEnvironment !== "production") {
        return jsonResponse(422, { error: "environment_mismatch" }, noCacheHeaders);
      }

      // Bind entitlement identifiers strictly to verified JWS claims (zero client fallback)
      productId = String(verifiedClaims.productId);
      transactionId = check.verifiedTransactionId;
      const claimOrig = check.verifiedOriginalTransactionId;
      if (reqOriginalTransactionId && reqOriginalTransactionId !== claimOrig) {
        return jsonResponse(422, { error: "jws_original_transaction_mismatch" }, noCacheHeaders);
      }
      originalTransactionId = claimOrig;
    }

    const nowMs = Date.now();
    const nowIso = new Date(nowMs).toISOString();
    let purchasedMs;
    let incomingExpiresIso = null;

    if (verifiedClaims) {
      // Strict fail-closed JWS mode: NEVER fall back to client payload dates or default plan duration.
      if (typeof verifiedClaims.purchaseDate !== "number" || !Number.isFinite(verifiedClaims.purchaseDate)) {
        return jsonResponse(422, { error: "invalid_jws_purchase_date" }, noCacheHeaders);
      }
      purchasedMs = verifiedClaims.purchaseDate;

      if (!plan.isLifetime) {
        if (typeof verifiedClaims.expiresDate !== "number" || !Number.isFinite(verifiedClaims.expiresDate)) {
          return jsonResponse(422, { error: "missing_jws_expires_date" }, noCacheHeaders);
        }
        if (verifiedClaims.expiresDate <= nowMs) {
          return jsonResponse(422, { error: "transaction_expired" }, noCacheHeaders);
        }
        incomingExpiresIso = new Date(verifiedClaims.expiresDate).toISOString();
      }
    } else {
      // Non-prod unsigned test harness path only (ALLOW_UNSIGNED_IOS_SYNC=true && !production)
      purchasedMs = parseIsoMs(payload.purchasedAt) ?? nowMs;
      if (!plan.isLifetime) {
        const explicitExpMs = parseIsoMs(payload.expiresAt);
        const computedExpMs = explicitExpMs ?? (purchasedMs + plan.durationDays * 86400_000);
        if (computedExpMs <= nowMs) {
          return jsonResponse(422, { error: "transaction_expired" }, noCacheHeaders);
        }
        incomingExpiresIso = new Date(computedExpMs).toISOString();
      }
    }
    const purchasedIso = new Date(purchasedMs).toISOString();

    const quarantineOwnershipConflict = async (existingOwnerUserId, reason) => {
      try {
        await env.DB.prepare(
          `INSERT INTO billing_ownership_conflicts (
             provider, original_transaction_id, transaction_id, existing_owner_user_id,
             claiming_user_id, product_id, environment, reason, status, created_at
           ) VALUES ('app_store', ?1, ?2, ?3, ?4, ?5, ?6, ?7, 'pending_review', ?8)`
        ).bind(
          originalTransactionId,
          transactionId,
          existingOwnerUserId,
          user.id,
          productId,
          verifiedEnvironment,
          reason,
          nowIso
        ).run();
      } catch {
        // Never silently reassign ownership even if quarantine log write fails
      }
    };

    // Pre-check: reject if this original_transaction_id is quarantined for historical multi-owner conflict
    // or already owned by a DIFFERENT account in legacy entitlement_transactions (never LIMIT 1 without user_id != ?).
    const quarantinedConflict = await env.DB.prepare(
      `SELECT existing_owner_user_id, reason FROM billing_ownership_conflicts
        WHERE provider = 'app_store'
          AND original_transaction_id = ?1
          AND status = 'pending_review'
          AND reason = 'historical_multi_owner_conflict'
        LIMIT 1`
    ).bind(originalTransactionId).first();
    if (quarantinedConflict) {
      return jsonResponse(409, { error: "transaction_owned_by_another_account", conflictQuarantined: true }, noCacheHeaders);
    }

    const otherTxOwner = await env.DB.prepare(
      `SELECT user_id FROM entitlement_transactions WHERE transaction_id = ?1 AND user_id != ?2 LIMIT 1`
    ).bind(transactionId, user.id).first();
    if (otherTxOwner) {
      await quarantineOwnershipConflict(otherTxOwner.user_id, "transaction_id_conflict");
      return jsonResponse(409, { error: "transaction_owned_by_another_account", conflictQuarantined: true }, noCacheHeaders);
    }

    const otherOrigOwner = await env.DB.prepare(
      `SELECT user_id FROM entitlement_transactions WHERE original_transaction_id = ?1 AND user_id != ?2 LIMIT 1`
    ).bind(originalTransactionId, user.id).first();
    if (otherOrigOwner) {
      await quarantineOwnershipConflict(otherOrigOwner.user_id, "original_transaction_id_conflict");
      return jsonResponse(409, { error: "transaction_owned_by_another_account", conflictQuarantined: true }, noCacheHeaders);
    }

    const incomingIsLifetime = plan.isLifetime ? 1 : 0;
    const incomingPlanId = plan.isLifetime ? "pro_lifetime" : plan.planId;
    const incomingIsActive = plan.isLifetime || (parseIsoMs(incomingExpiresIso) ?? 0) > nowMs;
    const incomingTier = incomingIsActive ? "pro" : "free";
    const incomingStatus = incomingIsActive ? "active" : "expired";
    const normalizedIncomingExpiresIso = plan.isLifetime ? null : incomingExpiresIso;

    // Atomic all-or-nothing DB statements:
    // 1) Claim ownership on (provider, original_transaction_id) PK without overwriting another owner.
    // 2) Update chain pointer strictly scoped to owner_user_id (allows same-account renewals).
    // 3) Insert transaction strictly if chain belongs to this user; update metadata strictly scoped to user_id.
    // 4) Conditionally upsert user_entitlements inside SQLite (no JS read-then-write):
    //    - requires BOTH chain ownership and transaction ownership in DB
    //    - lifetime strictly dominates non-lifetime
    //    - expires_at is strictly monotonic non-decreasing (never shrinks on out-of-order short subscription)
    const stmtClaimChain = env.DB.prepare(
      `INSERT OR IGNORE INTO billing_subscription_chains (
         provider, original_transaction_id, owner_user_id, latest_transaction_id,
         product_id, environment, created_at, updated_at
       ) VALUES ('app_store', ?1, ?2, ?3, ?4, ?5, ?6, ?6)`
    ).bind(
      originalTransactionId,
      user.id,
      transactionId,
      productId,
      verifiedEnvironment,
      nowIso
    );

    const stmtUpdateChain = env.DB.prepare(
      `UPDATE billing_subscription_chains
          SET latest_transaction_id = ?1,
              product_id = ?2,
              environment = ?3,
              updated_at = ?4
        WHERE provider = 'app_store'
          AND original_transaction_id = ?5
          AND owner_user_id = ?6`
    ).bind(
      transactionId,
      productId,
      verifiedEnvironment,
      nowIso,
      originalTransactionId,
      user.id
    );

    const stmtInsertTx = env.DB.prepare(
      `INSERT OR IGNORE INTO entitlement_transactions (
         transaction_id, original_transaction_id, user_id, platform, product_id,
         environment, purchased_at, expires_at, revoked_at, raw_jws_sha256, created_at
       )
       SELECT ?1, ?2, ?3, 'ios', ?4, ?5, ?6, ?7, NULL, ?8, ?9
        WHERE EXISTS (
          SELECT 1 FROM billing_subscription_chains
           WHERE provider = 'app_store'
             AND original_transaction_id = ?2
             AND owner_user_id = ?3
        )`
    ).bind(
      transactionId,
      originalTransactionId,
      user.id,
      productId,
      verifiedEnvironment,
      purchasedIso,
      normalizedIncomingExpiresIso,
      jwsSha256,
      nowIso
    );

    const stmtUpdateTx = env.DB.prepare(
      `UPDATE entitlement_transactions
          SET product_id = ?1,
              environment = ?2,
              purchased_at = ?3,
              expires_at = ?4,
              raw_jws_sha256 = ?5
        WHERE transaction_id = ?6
          AND user_id = ?7
          AND EXISTS (
            SELECT 1 FROM billing_subscription_chains
             WHERE provider = 'app_store'
               AND original_transaction_id = ?8
               AND owner_user_id = ?7
          )`
    ).bind(
      productId,
      verifiedEnvironment,
      purchasedIso,
      normalizedIncomingExpiresIso,
      jwsSha256,
      transactionId,
      user.id,
      originalTransactionId
    );

    const stmtUpsertEntitlement = env.DB.prepare(
      `INSERT INTO user_entitlements (
         user_id, tier, plan_id, source, status, is_lifetime, expires_at,
         original_transaction_id, latest_transaction_id, updated_at
       )
       SELECT ?1, ?2, ?3, 'app_store', ?4, ?5, ?6, ?7, ?8, ?9
        WHERE EXISTS (
          SELECT 1 FROM billing_subscription_chains
           WHERE provider = 'app_store'
             AND original_transaction_id = ?7
             AND owner_user_id = ?1
        )
          AND EXISTS (
          SELECT 1 FROM entitlement_transactions
           WHERE transaction_id = ?8
             AND user_id = ?1
        )
       ON CONFLICT(user_id) DO UPDATE SET
         is_lifetime = CASE
           WHEN user_entitlements.is_lifetime = 1 OR excluded.is_lifetime = 1 THEN 1
           ELSE 0
         END,
         expires_at = CASE
           WHEN user_entitlements.is_lifetime = 1 OR excluded.is_lifetime = 1 THEN NULL
           WHEN user_entitlements.expires_at IS NULL THEN excluded.expires_at
           WHEN excluded.expires_at IS NULL THEN user_entitlements.expires_at
           WHEN julianday(excluded.expires_at) > julianday(user_entitlements.expires_at) THEN excluded.expires_at
           ELSE user_entitlements.expires_at
         END,
         plan_id = CASE
           WHEN user_entitlements.is_lifetime = 1 OR excluded.is_lifetime = 1 THEN 'pro_lifetime'
           WHEN user_entitlements.expires_at IS NULL THEN excluded.plan_id
           WHEN excluded.expires_at IS NOT NULL AND julianday(excluded.expires_at) >= julianday(user_entitlements.expires_at) THEN excluded.plan_id
           ELSE user_entitlements.plan_id
         END,
         source = CASE
           WHEN user_entitlements.is_lifetime = 1 AND excluded.is_lifetime = 0 THEN user_entitlements.source
           WHEN excluded.is_lifetime = 1 THEN excluded.source
           WHEN user_entitlements.expires_at IS NULL THEN excluded.source
           WHEN excluded.expires_at IS NOT NULL AND julianday(excluded.expires_at) >= julianday(user_entitlements.expires_at) THEN excluded.source
           ELSE user_entitlements.source
         END,
         tier = CASE
           WHEN user_entitlements.is_lifetime = 1 OR excluded.is_lifetime = 1 THEN 'pro'
           WHEN (
             CASE
               WHEN user_entitlements.expires_at IS NULL THEN excluded.expires_at
               WHEN excluded.expires_at IS NULL THEN user_entitlements.expires_at
               WHEN julianday(excluded.expires_at) > julianday(user_entitlements.expires_at) THEN excluded.expires_at
               ELSE user_entitlements.expires_at
             END
           ) IS NOT NULL AND julianday(
             CASE
               WHEN user_entitlements.expires_at IS NULL THEN excluded.expires_at
               WHEN excluded.expires_at IS NULL THEN user_entitlements.expires_at
               WHEN julianday(excluded.expires_at) > julianday(user_entitlements.expires_at) THEN excluded.expires_at
               ELSE user_entitlements.expires_at
             END
           ) > julianday(?9) THEN 'pro'
           ELSE 'free'
         END,
         status = CASE
           WHEN user_entitlements.is_lifetime = 1 OR excluded.is_lifetime = 1 THEN 'active'
           WHEN (
             CASE
               WHEN user_entitlements.expires_at IS NULL THEN excluded.expires_at
               WHEN excluded.expires_at IS NULL THEN user_entitlements.expires_at
               WHEN julianday(excluded.expires_at) > julianday(user_entitlements.expires_at) THEN excluded.expires_at
               ELSE user_entitlements.expires_at
             END
           ) IS NOT NULL AND julianday(
             CASE
               WHEN user_entitlements.expires_at IS NULL THEN excluded.expires_at
               WHEN excluded.expires_at IS NULL THEN user_entitlements.expires_at
               WHEN julianday(excluded.expires_at) > julianday(user_entitlements.expires_at) THEN excluded.expires_at
               ELSE user_entitlements.expires_at
             END
           ) > julianday(?9) THEN 'active'
           ELSE 'expired'
         END,
         original_transaction_id = CASE
           WHEN user_entitlements.is_lifetime = 1 AND excluded.is_lifetime = 0 THEN user_entitlements.original_transaction_id
           ELSE excluded.original_transaction_id
         END,
         latest_transaction_id = CASE
           WHEN user_entitlements.is_lifetime = 1 AND excluded.is_lifetime = 0 THEN user_entitlements.latest_transaction_id
           ELSE excluded.latest_transaction_id
         END,
         updated_at = excluded.updated_at`
    ).bind(
      user.id,
      incomingTier,
      incomingPlanId,
      incomingStatus,
      incomingIsLifetime,
      normalizedIncomingExpiresIso,
      originalTransactionId,
      transactionId,
      nowIso
    );

    const atomicBatch = [
      stmtClaimChain,
      stmtUpdateChain,
      stmtInsertTx,
      stmtUpdateTx,
      stmtUpsertEntitlement,
    ];

    try {
      if (typeof env.DB.batch === "function") {
        // Real D1 and SQLite transactional adapter execute the entire batch in one atomic transaction.
        // Any write error rolls back all 5 statements together without ever deleting another request's ownership.
        await env.DB.batch(atomicBatch);
      } else {
        // Fallback for minimal non-transactional mock D1 harnesses: execute in order and NEVER delete
        // a chain row that is referenced by any other persisted transaction.
        const claimRes = await stmtClaimChain.run();
        const createdChainRow = Number(claimRes?.meta?.changes || 0) > 0;
        if (!createdChainRow) await stmtUpdateChain.run();
        const txRes = await stmtInsertTx.run();
        const createdTxRow = Number(txRes?.meta?.changes || 0) > 0;
        if (!createdTxRow) await stmtUpdateTx.run();
        try {
          await stmtUpsertEntitlement.run();
        } catch (innerErr) {
          if (createdTxRow) {
            try {
              await env.DB.prepare(
                `DELETE FROM entitlement_transactions WHERE transaction_id = ?1 AND user_id = ?2`
              ).bind(transactionId, user.id).run();
            } catch {}
          }
          if (createdChainRow) {
            try {
              await env.DB.prepare(
                `DELETE FROM billing_subscription_chains
                  WHERE provider = 'app_store'
                    AND original_transaction_id = ?1
                    AND owner_user_id = ?2
                    AND NOT EXISTS (
                      SELECT 1 FROM entitlement_transactions
                       WHERE original_transaction_id = ?1 AND user_id = ?2
                    )`
              ).bind(originalTransactionId, user.id).run();
            } catch {}
          }
          throw innerErr;
        }
      }
    } catch {
      return jsonResponse(503, { error: "entitlement_persistence_failed" }, noCacheHeaders);
    }

    // Verify ownership after atomic batch: if another account already owned the chain or transaction,
    // the conditional WHERE EXISTS prevented any write for this user — quarantine the conflict and return 409.
    const chainOwnerRow = await env.DB.prepare(
      `SELECT owner_user_id FROM billing_subscription_chains
        WHERE provider = 'app_store' AND original_transaction_id = ?1
        LIMIT 1`
    ).bind(originalTransactionId).first();
    if (chainOwnerRow && chainOwnerRow.owner_user_id !== user.id) {
      await quarantineOwnershipConflict(chainOwnerRow.owner_user_id, "original_transaction_id_race_conflict");
      return jsonResponse(409, { error: "transaction_owned_by_another_account", conflictQuarantined: true }, noCacheHeaders);
    }

    const txOwnerRow = await env.DB.prepare(
      `SELECT user_id FROM entitlement_transactions WHERE transaction_id = ?1 LIMIT 1`
    ).bind(transactionId).first();
    if (txOwnerRow && txOwnerRow.user_id !== user.id) {
      await quarantineOwnershipConflict(txOwnerRow.user_id, "transaction_id_race_conflict");
      return jsonResponse(409, { error: "transaction_owned_by_another_account", conflictQuarantined: true }, noCacheHeaders);
    }

    const entitlement = await getUserEntitlement(env.DB, user.id, env);
    return jsonResponse(200, { ok: true, synced: true, entitlement }, noCacheHeaders);
  }

  // 4. POST /v1/billing/redeem — Activate redemption code (Android CN / Cross-platform)
  if (url.pathname === "/v1/billing/redeem") {
    const user = await resolveAuthenticatedUser(request, env);
    if (!user) return jsonResponse(401, { error: "unauthorized" }, noCacheHeaders);

    const canonical = normalizeRedeemCode(payload.code);
    const platform = normalizePlatform(payload.platform || user.platform);
    if (canonical.length < 8 || canonical.length > 32) {
      return jsonResponse(422, { error: "invalid_redeem_code_format" }, noCacheHeaders);
    }

    const codeHash = await sha256Hex(canonical);
    const codeRow = await env.DB.prepare(
      `SELECT code_hash, code_prefix, plan_id, duration_days, is_lifetime, max_uses, used_count, expires_at, revoked
         FROM redeem_codes
        WHERE code_hash = ?1
        LIMIT 1`
    ).bind(codeHash).first();

    if (!codeRow) {
      return jsonResponse(404, { error: "invalid_redeem_code" }, noCacheHeaders);
    }
    if (Number(codeRow.revoked || 0) === 1) {
      return jsonResponse(410, { error: "redeem_code_revoked" }, noCacheHeaders);
    }
    const nowMs = Date.now();
    const nowIso = new Date(nowMs).toISOString();
    const codeExpMs = parseIsoMs(codeRow.expires_at);
    if (codeExpMs !== null && codeExpMs <= nowMs) {
      return jsonResponse(410, { error: "redeem_code_expired" }, noCacheHeaders);
    }

    // Check if this user already redeemed this exact code
    const alreadyRedeemed = await env.DB.prepare(
      `SELECT id FROM redeem_redemptions WHERE code_hash = ?1 AND user_id = ?2 LIMIT 1`
    ).bind(codeHash, user.id).first();
    if (alreadyRedeemed) {
      return jsonResponse(409, { error: "redeem_code_already_used_by_user" }, noCacheHeaders);
    }

    // Atomic compare-and-increment to prevent concurrent over-redemption
    const consumed = await env.DB.prepare(
      `UPDATE redeem_codes
          SET used_count = used_count + 1
        WHERE code_hash = ?1 AND revoked = 0 AND used_count < max_uses`
    ).bind(codeHash).run();

    if (!consumed?.meta?.changes) {
      return jsonResponse(409, { error: "redeem_code_exhausted" }, noCacheHeaders);
    }

    await env.DB.prepare(
      `INSERT INTO redeem_redemptions (code_hash, user_id, platform, plan_id, redeemed_at)
       VALUES (?1, ?2, ?3, ?4, ?5)`
    ).bind(codeHash, user.id, platform, codeRow.plan_id, nowIso).run();

    // Stack duration on top of any active Pro expiration, or upgrade to lifetime
    const current = await env.DB.prepare(
      `SELECT tier, plan_id, source, is_lifetime, expires_at FROM user_entitlements WHERE user_id = ?1 LIMIT 1`
    ).bind(user.id).first();

    const codeIsLifetime = Number(codeRow.is_lifetime || 0) === 1;
    const currentIsLifetime = Number(current?.is_lifetime || 0) === 1;
    const finalIsLifetime = codeIsLifetime || currentIsLifetime;
    const durationDays = Math.max(0, Number(codeRow.duration_days || 0));

    let finalExpiresIso = null;
    if (!finalIsLifetime) {
      const currentExpMs = parseIsoMs(current?.expires_at);
      const baseMs = currentExpMs !== null && currentExpMs > nowMs ? currentExpMs : nowMs;
      finalExpiresIso = new Date(baseMs + durationDays * 86400_000).toISOString();
    }

    const finalPlanId = finalIsLifetime ? "pro_lifetime" : codeRow.plan_id;

    await env.DB.prepare(
      `INSERT INTO user_entitlements (
         user_id, tier, plan_id, source, status, is_lifetime, expires_at, updated_at
       ) VALUES (?1, 'pro', ?2, 'redeem_code', 'active', ?3, ?4, ?5)
       ON CONFLICT(user_id) DO UPDATE SET
         tier = 'pro',
         plan_id = excluded.plan_id,
         source = excluded.source,
         status = 'active',
         is_lifetime = excluded.is_lifetime,
         expires_at = excluded.expires_at,
         updated_at = excluded.updated_at`
    ).bind(user.id, finalPlanId, finalIsLifetime ? 1 : 0, finalExpiresIso, nowIso).run();

    const entitlement = await getUserEntitlement(env.DB, user.id, env);
    return jsonResponse(200, {
      ok: true,
      redeemedPlanId: codeRow.plan_id,
      durationDays,
      isLifetime: codeIsLifetime,
      entitlement
    }, noCacheHeaders);
  }

  // 5. POST /v1/billing/admin/codes/generate — Operator batch code issuance
  if (url.pathname === "/v1/billing/admin/codes/generate") {
    const authErr = verifyBillingAdmin();
    if (authErr) return authErr;

    const planId = typeof payload.planId === "string" ? payload.planId.trim() : "pro_365d";
    const spec = REDEEM_PLAN_SPECS[planId];
    if (!spec) {
      return jsonResponse(422, { error: "invalid_plan_id" }, noCacheHeaders);
    }
    const count = Math.max(1, Math.min(100, Math.floor(Number(payload.count) || 1)));
    const maxUses = Math.max(1, Math.min(10000, Math.floor(Number(payload.maxUses) || 1)));
    const batchName = typeof payload.batchName === "string" && payload.batchName.trim()
      ? payload.batchName.trim().slice(0, 64)
      : `batch_${todayUTC()}`;
    const expiresAt = typeof payload.expiresAt === "string" && parseIsoMs(payload.expiresAt) !== null
      ? new Date(parseIsoMs(payload.expiresAt)).toISOString()
      : null;

    const nowIso = new Date().toISOString();
    const generatedCodes = [];

    for (let i = 0; i < count; i++) {
      const formatted = generateFormattedRedeemCode();
      const canonical = normalizeRedeemCode(formatted);
      const codeHash = await sha256Hex(canonical);
      const codePrefix = formatted.slice(0, 7);
      await env.DB.prepare(
        `INSERT INTO redeem_codes (
           code_hash, code_prefix, plan_id, duration_days, is_lifetime,
           batch_name, max_uses, used_count, expires_at, revoked, created_at
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, 0, ?8, 0, ?9)`
      ).bind(
        codeHash,
        codePrefix,
        spec.planId,
        spec.durationDays,
        spec.isLifetime ? 1 : 0,
        batchName,
        maxUses,
        expiresAt,
        nowIso
      ).run();
      generatedCodes.push(formatted);
    }

    return jsonResponse(200, {
      ok: true,
      batchName,
      planId: spec.planId,
      durationDays: spec.durationDays,
      isLifetime: spec.isLifetime,
      maxUses,
      expiresAt,
      codes: generatedCodes
    }, noCacheHeaders);
  }

  // 6. POST /v1/billing/admin/codes/revoke — Revoke a specific code or entire batch
  if (url.pathname === "/v1/billing/admin/codes/revoke") {
    const authErr = verifyBillingAdmin();
    if (authErr) return authErr;

    const rawCode = typeof payload.code === "string" ? payload.code.trim() : "";
    const batchName = typeof payload.batchName === "string" ? payload.batchName.trim() : "";

    if (!rawCode && !batchName) {
      return jsonResponse(422, { error: "missing_revoke_target" }, noCacheHeaders);
    }

    let revokedCount = 0;
    if (rawCode) {
      const canonical = normalizeRedeemCode(rawCode);
      if (canonical.length < 8) {
        return jsonResponse(422, { error: "invalid_redeem_code" }, noCacheHeaders);
      }
      const codeHash = await sha256Hex(canonical);
      const res = await env.DB.prepare(
        `UPDATE redeem_codes SET revoked = 1 WHERE code_hash = ?1 AND revoked = 0`
      ).bind(codeHash).run();
      revokedCount = Number(res?.meta?.changes || 0);
    } else {
      const res = await env.DB.prepare(
        `UPDATE redeem_codes SET revoked = 1 WHERE batch_name = ?1 AND revoked = 0`
      ).bind(batchName).run();
      revokedCount = Number(res?.meta?.changes || 0);
    }

    return jsonResponse(200, {
      ok: true,
      revokedCount,
      target: rawCode ? "code" : "batch",
      batchName: batchName || undefined
    }, noCacheHeaders);
  }

  // 7. POST /v1/billing/admin/grant — Direct Pro grant/extension for KOL seeding & customer support
  if (url.pathname === "/v1/billing/admin/grant") {
    const authErr = verifyBillingAdmin();
    if (authErr) return authErr;

    const targetUserId = typeof payload.userId === "string" ? payload.userId.trim() : "";
    const targetUsername = typeof payload.username === "string" ? payload.username.trim() : "";
    if (!targetUserId && !targetUsername) {
      return jsonResponse(422, { error: "missing_target_user" }, noCacheHeaders);
    }

    const userRow = targetUserId
      ? await env.DB.prepare(
          `SELECT id, username, display_name FROM users WHERE id = ?1 LIMIT 1`
        ).bind(targetUserId).first()
      : await env.DB.prepare(
          `SELECT id, username, display_name FROM users WHERE LOWER(username) = LOWER(?1) LIMIT 1`
        ).bind(targetUsername).first();

    if (!userRow) {
      return jsonResponse(404, { error: "user_not_found" }, noCacheHeaders);
    }

    const rawPlanId = typeof payload.planId === "string" && payload.planId.trim()
      ? payload.planId.trim()
      : "";
    const hasCustomDays = payload.durationDays !== undefined && payload.durationDays !== null;
    const explicitLifetime = payload.isLifetime === true;

    let planId = "pro_30d";
    let grantDays = 30;
    let grantIsLifetime = false;

    if (explicitLifetime) {
      planId = "pro_lifetime";
      grantDays = 0;
      grantIsLifetime = true;
    } else if (rawPlanId) {
      const spec = REDEEM_PLAN_SPECS[rawPlanId];
      if (!spec) {
        return jsonResponse(422, { error: "invalid_plan_id" }, noCacheHeaders);
      }
      planId = spec.planId;
      grantDays = spec.durationDays;
      grantIsLifetime = spec.isLifetime;
    } else if (hasCustomDays) {
      const parsedDays = Math.floor(Number(payload.durationDays));
      if (!Number.isFinite(parsedDays) || parsedDays < 1 || parsedDays > 3650) {
        return jsonResponse(422, { error: "invalid_duration_days" }, noCacheHeaders);
      }
      planId = `pro_custom_${parsedDays}d`;
      grantDays = parsedDays;
      grantIsLifetime = false;
    }

    const reason = typeof payload.reason === "string" && payload.reason.trim()
      ? payload.reason.trim().slice(0, 64)
      : "operator_grant";

    const nowMs = Date.now();
    const nowIso = new Date(nowMs).toISOString();

    const current = await env.DB.prepare(
      `SELECT tier, plan_id, source, is_lifetime, expires_at FROM user_entitlements WHERE user_id = ?1 LIMIT 1`
    ).bind(userRow.id).first();

    const currentIsLifetime = Number(current?.is_lifetime || 0) === 1;
    const finalIsLifetime = grantIsLifetime || currentIsLifetime;

    let finalExpiresIso = null;
    if (!finalIsLifetime) {
      const currentExpMs = parseIsoMs(current?.expires_at);
      const baseMs = currentExpMs !== null && currentExpMs > nowMs ? currentExpMs : nowMs;
      finalExpiresIso = new Date(baseMs + grantDays * 86400_000).toISOString();
    }

    const finalPlanId = finalIsLifetime ? "pro_lifetime" : planId;
    const txId = `admin_grant_${crypto.randomUUID()}`;

    await env.DB.prepare(
      `INSERT INTO user_entitlements (
         user_id, tier, plan_id, source, status, is_lifetime, expires_at, updated_at
       ) VALUES (?1, 'pro', ?2, 'admin_grant', 'active', ?3, ?4, ?5)
       ON CONFLICT(user_id) DO UPDATE SET
         tier = 'pro',
         plan_id = excluded.plan_id,
         source = excluded.source,
         status = 'active',
         is_lifetime = excluded.is_lifetime,
         expires_at = excluded.expires_at,
         updated_at = excluded.updated_at`
    ).bind(userRow.id, finalPlanId, finalIsLifetime ? 1 : 0, finalExpiresIso, nowIso).run();

    await env.DB.prepare(
      `INSERT INTO entitlement_transactions (
         transaction_id, original_transaction_id, user_id, platform, product_id,
         environment, purchased_at, expires_at, revoked_at, raw_jws_sha256, created_at
       ) VALUES (?1, ?1, ?2, 'admin', ?3, ?4, ?5, ?6, NULL, NULL, ?5)`
    ).bind(txId, userRow.id, finalPlanId, `admin:${reason}`, nowIso, finalExpiresIso).run();

    const entitlement = await getUserEntitlement(env.DB, userRow.id, env);
    return jsonResponse(200, {
      ok: true,
      user: {
        id: userRow.id,
        username: userRow.username,
        displayName: userRow.display_name
      },
      grantedPlanId: finalPlanId,
      durationDays: finalIsLifetime ? 0 : grantDays,
      isLifetime: finalIsLifetime,
      transactionId: txId,
      reason,
      entitlement
    }, noCacheHeaders);
  }

  return jsonResponse(404, { error: "not_found" }, noCacheHeaders);
}
