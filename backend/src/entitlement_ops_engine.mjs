/**
 * Stages 86–95 Readiness — Entitlements, Cross-Device Sync Reconciliation,
 * Redeem Code Lifecycle, Admin Audit Log Hygiene & Account Deletion Checklist.
 * Zero external dependencies, zero network cost, real billing stays OFF by default.
 */

const REDEEM_CODE_RE = /^PY-[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$/;
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

const ALLOWED_ADMIN_ACTIONS = new Set([
  "redeem_code_batch_created",
  "redeem_code_revoked",
  "entitlement_granted",
  "entitlement_revoked",
  "content_withdrawn",
  "content_rolled_back",
  "feature_flag_updated",
]);

const SENSITIVE_AUDIT_KEYS = new Set([
  "password", "token", "authorization", "secret", "email", "phone", "rawReceipt", "jws", "cardNumber"
]);

export const TIER_QUOTAS = Object.freeze({
  free: Object.freeze({ dailyTranslateLimit: 10, offlinePacks: true, cloudSyncDomains: 8, prioritySupport: false }),
  trial: Object.freeze({ dailyTranslateLimit: 100, offlinePacks: true, cloudSyncDomains: 8, prioritySupport: false }),
  pro: Object.freeze({ dailyTranslateLimit: 100, offlinePacks: true, cloudSyncDomains: 8, prioritySupport: true }),
  lifetime: Object.freeze({ dailyTranslateLimit: 100, offlinePacks: true, cloudSyncDomains: 8, prioritySupport: true }),
});

/**
 * Stage 86/88: Fail-closed server-authoritative entitlement resolution.
 * Never trusts client-claimed tier when server record is absent/expired.
 */
export function resolveEffectiveTier(serverEntitlement = null, nowMs = Date.now(), graceHours = 0) {
  if (!serverEntitlement || typeof serverEntitlement !== "object") {
    return { tier: "free", active: true, inGracePeriod: false, quotas: TIER_QUOTAS.free };
  }
  const rawTier = String(serverEntitlement.tier || "free").trim().toLowerCase();
  if (rawTier === "free") {
    return { tier: "free", active: true, inGracePeriod: false, quotas: TIER_QUOTAS.free };
  }
  if (rawTier === "lifetime" && serverEntitlement.revoked !== true) {
    return { tier: "lifetime", active: true, inGracePeriod: false, quotas: TIER_QUOTAS.lifetime };
  }
  if (serverEntitlement.revoked === true) {
    return { tier: "free", active: true, inGracePeriod: false, reason: "revoked", quotas: TIER_QUOTAS.free };
  }
  const normalizedTier = rawTier === "trial" ? "trial" : rawTier === "pro" ? "pro" : "free";
  if (normalizedTier === "free") {
    return { tier: "free", active: true, inGracePeriod: false, quotas: TIER_QUOTAS.free };
  }
  const expiresMs = Date.parse(String(serverEntitlement.expiresAt || ""));
  if (!Number.isFinite(expiresMs)) {
    return { tier: "free", active: true, inGracePeriod: false, reason: "invalid_expiry", quotas: TIER_QUOTAS.free };
  }
  if (nowMs <= expiresMs) {
    return { tier: normalizedTier, active: true, inGracePeriod: false, quotas: TIER_QUOTAS[normalizedTier] };
  }
  const graceMs = Math.max(0, Number(graceHours) || 0) * 3600 * 1000;
  if (graceMs > 0 && nowMs <= expiresMs + graceMs) {
    return { tier: normalizedTier, active: true, inGracePeriod: true, quotas: TIER_QUOTAS[normalizedTier] };
  }
  return { tier: "free", active: true, inGracePeriod: false, reason: "expired", quotas: TIER_QUOTAS.free };
}

/**
 * Stage 87: Reconcile entitlement snapshots across iOS/Android/server.
 * Server-verified snapshots always outrank unverified client claims.
 */
export function reconcileCrossDeviceEntitlement(snapshots = []) {
  const valid = (snapshots || []).filter((s) => s && typeof s === "object");
  if (valid.length === 0) return null;
  const sorted = [...valid].sort((a, b) => {
    const av = a.verifiedByServer === true ? 1 : 0;
    const bv = b.verifiedByServer === true ? 1 : 0;
    if (av !== bv) return bv - av;
    const at = Date.parse(String(a.updatedAt || "")) || 0;
    const bt = Date.parse(String(b.updatedAt || "")) || 0;
    return bt - at;
  });
  return sorted[0];
}

/**
 * Stage 89: Redeem code format validation & deterministic/crypto batch generation.
 */
export function validateRedeemCodeFormat(code) {
  return REDEEM_CODE_RE.test(String(code || "").trim().toUpperCase());
}

export function generateRedeemCodeBatch(count = 1, { prefix = "PY", randomByteFn = null } = {}) {
  const n = Math.min(Math.max(1, Math.floor(Number(count) || 1)), 500);
  const nextByte = randomByteFn || (() => {
    if (!globalThis.crypto?.getRandomValues) {
      throw new Error("web_crypto_unavailable");
    }
    const arr = new Uint8Array(1);
    globalThis.crypto.getRandomValues(arr);
    return arr[0];
  });
  const codes = new Set();
  const maxAttempts = n * 20;
  let attempts = 0;
  while (codes.size < n && attempts < maxAttempts) {
    attempts++;
    const seg = () => {
      let s = "";
      for (let i = 0; i < 4; i++) s += CODE_ALPHABET[nextByte() % CODE_ALPHABET.length];
      return s;
    };
    codes.add(`${prefix}-${seg()}-${seg()}-${seg()}`);
  }
  return Array.from(codes);
}

/**
 * Stage 89: Single-use redeem code state machine with idempotency for same user.
 */
export function redeemCodeTransition(record, userId, nowMs = Date.now()) {
  if (!record || typeof record !== "object") return { ok: false, error: "code_not_found" };
  const uid = String(userId || "").trim();
  if (!uid) return { ok: false, error: "missing_user_id" };
  if (record.revoked === true) return { ok: false, error: "code_revoked" };
  const expiresMs = Date.parse(String(record.expiresAt || ""));
  if (Number.isFinite(expiresMs) && nowMs > expiresMs) {
    return { ok: false, error: "code_expired" };
  }
  if (record.redeemedBy) {
    if (record.redeemedBy === uid) {
      return { ok: true, idempotent: true, record };
    }
    return { ok: false, error: "code_already_redeemed" };
  }
  return {
    ok: true,
    idempotent: false,
    record: {
      ...record,
      redeemedBy: uid,
      redeemedAt: new Date(nowMs).toISOString(),
    },
  };
}

/**
 * Stage 90: Sanitize admin operation audit entry before persisting.
 */
export function formatAdminAuditEntry({ actorId, action, targetId = "", metadata = {}, timestamp = new Date().toISOString() } = {}) {
  const act = String(action || "").trim();
  if (!String(actorId || "").trim()) return { ok: false, error: "missing_actor_id" };
  if (!ALLOWED_ADMIN_ACTIONS.has(act)) return { ok: false, error: "disallowed_action" };
  const cleanMeta = {};
  for (const [k, v] of Object.entries(metadata || {})) {
    if (SENSITIVE_AUDIT_KEYS.has(k)) continue;
    if (typeof v === "string" && (v.length > 120 || /@|Bearer\s+/i.test(v))) continue;
    if (["string", "number", "boolean"].includes(typeof v)) cleanMeta[k] = v;
  }
  return {
    ok: true,
    entry: {
      actorId: String(actorId).trim(),
      action: act,
      targetId: String(targetId || "").trim(),
      metadata: cleanMeta,
      timestamp,
    },
  };
}

/**
 * Stage 94: Verify account deletion plan covers every required user-data table.
 */
export function verifyDeletionCascadeCoverage(requiredTables = [], deletedTables = []) {
  const covered = new Set((deletedTables || []).map((t) => String(t).trim().toLowerCase()).filter(Boolean));
  const missing = (requiredTables || [])
    .map((t) => String(t).trim())
    .filter((t) => t && !covered.has(t.toLowerCase()));
  return {
    complete: missing.length === 0,
    missing,
  };
}
