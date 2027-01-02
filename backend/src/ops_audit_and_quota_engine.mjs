/**
 * D06 / D08 / I01 / I02 / I06 — Lookup Privacy Preview, Controlled Lexicon Intake,
 * Frozen Free Tier Matrix, Scoped Admin Guard & Native-Review Sampling Planner.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

export const FROZEN_FREE_CAPABILITIES = Object.freeze([
  "offline_dictionary",
  "alphabet_and_grammar_courses",
  "daily_translate_10",
  "vocab_review_sm2",
  "mistake_book",
  "trade_workbench_offline",
  "study_abroad_offline_guide",
]);

/**
 * D06-02: Build explicit privacy disclosure preview before any online lookup request.
 */
export function buildLookupRequestPreview({ query = "", serviceName = "Pangyi Lexicon API" } = {}) {
  const clean = String(query || "").trim().slice(0, 80);
  return {
    querySent: clean,
    targetService: String(serviceName || "").trim(),
    includesPrivateContext: false,
  };
}

/**
 * D08-01/02: Validate admin-only controlled lexicon intake metadata.
 */
export function validateControlledLexiconBatch({
  isAdmin = false,
  author = "",
  sourceUrl = "",
  acquiredDate = "",
  license = "",
} = {}) {
  const errors = [];
  if (isAdmin !== true) errors.push("admin_required");
  if (!String(author || "").trim()) errors.push("missing_author");
  if (!/^https:\/\//i.test(String(sourceUrl || "").trim())) errors.push("invalid_https_source_url");
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(acquiredDate || "").trim())) errors.push("invalid_acquired_date");
  if (!String(license || "").trim()) errors.push("missing_license");
  return { allowed: errors.length === 0, errors };
}

/**
 * I01-03: Return distinct quota hints for guest vs signed-in free vs pro users.
 */
export function getQuotaHintMessage({ signedIn = false, tier = "free", remaining = 0 } = {}) {
  const rem = Math.max(0, Math.floor(Number(remaining) || 0));
  if (!signedIn) {
    return { audience: "guest", message: `游客模式今日剩余 ${rem} 次在线翻译，登录后可跨端同步学习进度。` };
  }
  if (tier === "pro" || tier === "lifetime" || tier === "trial") {
    return { audience: "pro", message: `会员额度今日剩余 ${rem} 次在线翻译。` };
  }
  return { audience: "free_signed_in", message: `免费账号今日剩余 ${rem} 次在线翻译（离线词典与课程不限次）。` };
}

/**
 * I02-01/02: Guard redeem batch creation (short expiry in test env + per-action admin scope check).
 */
export function authorizeAdminRedeemBatch({
  envName = "dev",
  actorScopes = [],
  expiryDays = 7,
  batchSize = 10,
} = {}) {
  const errors = [];
  const scopes = new Set((actorScopes || []).map((s) => String(s)));
  if (!scopes.has("redeem:batch:create")) errors.push("missing_admin_scope");
  if (envName === "dev" && (Number(expiryDays) <= 0 || Number(expiryDays) > 14)) {
    errors.push("test_batch_must_have_short_expiry");
  }
  if (!Number.isInteger(batchSize) || batchSize < 1 || batchSize > 500) {
    errors.push("invalid_batch_size");
  }
  return { allowed: errors.length === 0, errors };
}

/**
 * I06-01/03: Build content dependency manifest & pre-release native-speaker sampling count.
 */
export function planNativeReviewSampling(items = [], { sampleRate = 0.1, minSample = 3 } = {}) {
  const list = (items || []).filter((it) => it && it.id);
  const target = list.length === 0 ? 0 : Math.min(list.length, Math.max(minSample, Math.ceil(list.length * sampleRate)));
  // Prioritize stress-sensitive or newly modified items deterministically
  const prioritized = [...list].sort((a, b) => Number(b.highRisk === true) - Number(a.highRisk === true));
  return {
    totalItems: list.length,
    sampleCount: target,
    sampledIds: prioritized.slice(0, target).map((it) => it.id),
  };
}
