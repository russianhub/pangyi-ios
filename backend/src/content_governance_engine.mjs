/**
 * Batches D08 / I04 / I06 + Stage 75 — Content Governance, License Gating,
 * Versioning, Correction Triage, Withdrawal Impact & Telemetry Sanitizer.
 * Zero external dependencies, zero network cost.
 */

const PII_TELEMETRY_KEYS = new Set([
  "text", "source", "sourceText", "translation", "translatedText",
  "essay", "note", "notes", "email", "phone", "password", "token", "authorization", "rawBody"
]);

const CORRECTION_TYPES = new Set([
  "stress", "typo", "grammar", "translation", "audio", "license", "other"
]);

const REVISION_STATUSES = new Set([
  "draft", "in_review", "approved", "published", "withdrawn"
]);

/**
 * D08: Validate that a content pack carries required license, author, source, and non-expired date.
 */
export function validateContentLicense(batch = {}, nowIso = new Date().toISOString()) {
  const errors = [];
  if (!String(batch.id || "").trim()) errors.push("missing_batch_id");
  if (!String(batch.author || "").trim()) errors.push("missing_author");
  if (!String(batch.source || "").trim()) errors.push("missing_source");
  if (!String(batch.license || "").trim()) errors.push("missing_license");
  if (!Array.isArray(batch.scopes) || batch.scopes.length === 0) errors.push("missing_scopes");
  if (batch.expiresAt && String(batch.expiresAt) < String(nowIso)) errors.push("license_expired");
  return {
    approved: errors.length === 0,
    errors,
  };
}

/**
 * I06: Remove withdrawn IDs immediately from search, recommendations, courses, and drills.
 */
export function filterActiveCatalog(items = [], withdrawnIds = []) {
  const blocked = new Set((withdrawnIds || []).map((id) => String(id).trim()).filter(Boolean));
  return (items || []).filter((item) => item && !blocked.has(String(item.id || "").trim()));
}

/**
 * I04-01/02: Strip any potential user content, PII, or credentials before telemetry emission.
 */
export function sanitizeDiagnosticEvent(event = {}) {
  const safe = {};
  for (const [k, v] of Object.entries(event || {})) {
    if (PII_TELEMETRY_KEYS.has(k)) continue;
    if (typeof v === "string" && v.length > 80) continue;
    if (typeof v === "string" && /@|https?:\/\/|\d{6,}/i.test(v)) continue;
    if (["string", "number", "boolean"].includes(typeof v)) {
      safe[k] = v;
    }
  }
  return safe;
}

/**
 * Stage 75: Parse strict semantic version `MAJOR.MINOR.PATCH`.
 */
export function parseSemver(version) {
  const m = /^(\d+)\.(\d+)\.(\d+)$/.exec(String(version || "").trim());
  if (!m) return null;
  return [Number(m[1]), Number(m[2]), Number(m[3])];
}

export function compareSemver(a, b) {
  const pa = parseSemver(a);
  const pb = parseSemver(b);
  if (!pa || !pb) return null;
  for (let i = 0; i < 3; i++) {
    if (pa[i] !== pb[i]) return pa[i] > pb[i] ? 1 : -1;
  }
  return 0;
}

/**
 * Stage 75: Create a validated content revision record.
 */
export function createRevisionRecord({
  contentId,
  version,
  status = "draft",
  reviewer = "",
  reason = "",
  itemCount = 0,
  checksum = "",
  createdAt = new Date().toISOString(),
} = {}) {
  const errors = [];
  const id = String(contentId || "").trim();
  const ver = String(version || "").trim();
  const st = String(status || "").trim();
  if (!id) errors.push("missing_content_id");
  if (!parseSemver(ver)) errors.push("invalid_semver");
  if (!REVISION_STATUSES.has(st)) errors.push("invalid_status");
  if ((st === "approved" || st === "published") && !String(reviewer || "").trim()) {
    errors.push("missing_reviewer_for_release");
  }
  if (st === "withdrawn" && !String(reason || "").trim()) {
    errors.push("missing_withdrawal_reason");
  }
  if (errors.length > 0) return { ok: false, errors };
  return {
    ok: true,
    record: {
      contentId: id,
      version: ver,
      status: st,
      reviewer: String(reviewer || "").trim(),
      reason: String(reason || "").trim().slice(0, 240),
      itemCount: Math.max(0, Math.floor(Number(itemCount) || 0)),
      checksum: String(checksum || "").trim(),
      createdAt,
    },
  };
}

/**
 * Stage 75: Triage user-submitted content correction tickets with priority & PII safety.
 */
export function triageCorrectionTicket(ticket = {}) {
  const errors = [];
  const contentId = String(ticket.contentId || "").trim();
  const category = String(ticket.category || "other").trim().toLowerCase();
  const summary = String(ticket.summary || "").trim();
  if (!contentId) errors.push("missing_content_id");
  if (!CORRECTION_TYPES.has(category)) errors.push("invalid_category");
  if (!summary) errors.push("missing_summary");
  if (summary.length > 400) errors.push("summary_too_long");
  if (errors.length > 0) return { accepted: false, errors };

  const redactedSummary = summary
    .replace(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, "[redacted-email]")
    .replace(/\+?\d[\d\s\-()]{6,}\d/g, "[redacted-phone]");

  const priority =
    category === "license" ? "p0_urgent" :
    category === "stress" || category === "grammar" || category === "translation" ? "p1_high" :
    "p2_normal";

  return {
    accepted: true,
    ticket: {
      contentId,
      category,
      priority,
      summary: redactedSummary,
      suggestedFix: String(ticket.suggestedFix || "").trim().slice(0, 240),
      status: "open",
    },
  };
}

/**
 * Stage 75: Plan a safe rollback to a prior approved/published revision.
 */
export function planContentRollback(revisions = [], targetVersion) {
  const targetVer = String(targetVersion || "").trim();
  if (!parseSemver(targetVer)) return { allowed: false, error: "invalid_target_version" };
  const target = (revisions || []).find((r) => r && r.version === targetVer);
  if (!target) return { allowed: false, error: "target_version_not_found" };
  if (target.status === "withdrawn") return { allowed: false, error: "cannot_rollback_to_withdrawn" };
  if (target.status !== "approved" && target.status !== "published") {
    return { allowed: false, error: "target_version_not_approved" };
  }
  const latest = (revisions || [])
    .filter((r) => r && parseSemver(r.version))
    .sort((a, b) => compareSemver(b.version, a.version))[0];
  return {
    allowed: true,
    fromVersion: latest ? latest.version : null,
    toVersion: target.version,
    itemCountDelta: latest ? target.itemCount - latest.itemCount : 0,
  };
}

/**
 * Stage 75: Dry-run impact check before withdrawing content IDs.
 */
export function previewWithdrawalImpact(catalogBySurface = {}, withdrawnIds = []) {
  const blocked = new Set((withdrawnIds || []).map((id) => String(id).trim()).filter(Boolean));
  const impact = {};
  let totalAffected = 0;
  for (const [surface, items] of Object.entries(catalogBySurface || {})) {
    const affectedIds = (items || [])
      .filter((item) => item && blocked.has(String(item.id || "").trim()))
      .map((item) => String(item.id).trim());
    impact[surface] = {
      affectedCount: affectedIds.length,
      affectedIds,
    };
    totalAffected += affectedIds.length;
  }
  return { totalAffected, impact };
}
