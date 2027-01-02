import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";

import {
  compareSemver,
  createRevisionRecord,
  triageCorrectionTicket,
  planContentRollback,
  previewWithdrawalImpact,
} from "../src/content_governance_engine.mjs";

import {
  resolveEffectiveTier,
  reconcileCrossDeviceEntitlement,
  validateRedeemCodeFormat,
  generateRedeemCodeBatch,
  redeemCodeTransition,
  formatAdminAuditEntry,
  verifyDeletionCascadeCoverage,
} from "../src/entitlement_ops_engine.mjs";

const testRandomByte = () => webcrypto.getRandomValues(new Uint8Array(1))[0];

test("Stage 75: semver comparison and revision validation", () => {
  assert.equal(compareSemver("1.2.0", "1.1.9"), 1);
  assert.equal(compareSemver("1.2.0", "1.2.0"), 0);
  assert.equal(compareSemver("1.0.0", "2.0.0"), -1);
  assert.equal(compareSemver("bad", "1.0.0"), null);

  assert.equal(createRevisionRecord({ contentId: "read-a1", version: "1.0.0", status: "published" }).ok, false);
  assert.equal(createRevisionRecord({ contentId: "read-a1", version: "1.0.0", status: "withdrawn" }).ok, false);
  const okRev = createRevisionRecord({
    contentId: "read-a1",
    version: "1.1.0",
    status: "published",
    reviewer: "pangyi-qa",
    itemCount: 6,
  });
  assert.equal(okRev.ok, true);
  assert.equal(okRev.record.version, "1.1.0");
});

test("Stage 75: correction ticket triage redacts PII and assigns priority", () => {
  const res = triageCorrectionTicket({
    contentId: "term-01",
    category: "stress",
    summary: "重音位置有误，联系 me@example.com 或 +7 999 123 4567",
  });
  assert.equal(res.accepted, true);
  assert.equal(res.ticket.priority, "p1_high");
  assert.ok(!res.ticket.summary.includes("me@example.com"));
  assert.ok(res.ticket.summary.includes("[redacted-email]"));
  assert.ok(res.ticket.summary.includes("[redacted-phone]"));

  const lic = triageCorrectionTicket({ contentId: "pack-2", category: "license", summary: "授权过期" });
  assert.equal(lic.ticket.priority, "p0_urgent");
});

test("Stage 75: rollback guard and withdrawal impact dry-run", () => {
  const revisions = [
    { version: "1.0.0", status: "published", itemCount: 10 },
    { version: "1.1.0", status: "withdrawn", itemCount: 11 },
    { version: "1.2.0", status: "published", itemCount: 12 },
  ];
  assert.equal(planContentRollback(revisions, "1.1.0").allowed, false);
  assert.equal(planContentRollback(revisions, "9.9.9").allowed, false);
  const plan = planContentRollback(revisions, "1.0.0");
  assert.equal(plan.allowed, true);
  assert.equal(plan.fromVersion, "1.2.0");
  assert.equal(plan.toVersion, "1.0.0");
  assert.equal(plan.itemCountDelta, -2);

  const preview = previewWithdrawalImpact(
    { reading: [{ id: "r1" }, { id: "r2" }], drills: [{ id: "r2" }, { id: "d1" }] },
    ["r2"]
  );
  assert.equal(preview.totalAffected, 2);
  assert.equal(preview.impact.reading.affectedCount, 1);
  assert.equal(preview.impact.drills.affectedCount, 1);
});

test("Stage 86-88: fail-closed entitlement resolution and cross-device reconciliation", () => {
  const now = Date.parse("2026-12-27T12:00:00Z");
  assert.equal(resolveEffectiveTier(null, now).tier, "free");
  assert.equal(resolveEffectiveTier({ tier: "pro", expiresAt: "2026-12-20T00:00:00Z" }, now).tier, "free");
  assert.equal(resolveEffectiveTier({ tier: "pro", expiresAt: "2026-12-27T11:00:00Z" }, now, 24).inGracePeriod, true);
  assert.equal(resolveEffectiveTier({ tier: "pro", expiresAt: "2027-01-27T00:00:00Z", revoked: true }, now).tier, "free");
  assert.equal(resolveEffectiveTier({ tier: "lifetime" }, now).tier, "lifetime");
  assert.equal(resolveEffectiveTier({ tier: "trial", expiresAt: "2027-01-01T00:00:00Z" }, now).quotas.dailyTranslateLimit, 100);

  const winner = reconcileCrossDeviceEntitlement([
    { tier: "pro", verifiedByServer: false, updatedAt: "2026-12-27T15:00:00Z" },
    { tier: "free", verifiedByServer: true, updatedAt: "2026-12-27T10:00:00Z" },
  ]);
  assert.equal(winner.tier, "free");
  assert.equal(winner.verifiedByServer, true);
});

test("Stage 89-90 & 94: redeem codes, admin audit sanitization, and deletion cascade", () => {
  const batch = generateRedeemCodeBatch(20, { randomByteFn: testRandomByte });
  assert.equal(batch.length, 20);
  assert.equal(new Set(batch).size, 20);
  assert.ok(batch.every((c) => validateRedeemCodeFormat(c)));
  assert.equal(validateRedeemCodeFormat("PY-0000-1111-OOOO"), false);

  const base = { code: batch[0], expiresAt: "2027-01-01T00:00:00Z", redeemedBy: null, revoked: false };
  const first = redeemCodeTransition(base, "user-a", Date.parse("2026-12-27T00:00:00Z"));
  assert.equal(first.ok, true);
  assert.equal(first.idempotent, false);

  const replaySame = redeemCodeTransition(first.record, "user-a", Date.parse("2026-12-27T01:00:00Z"));
  assert.equal(replaySame.ok, true);
  assert.equal(replaySame.idempotent, true);

  const replayOther = redeemCodeTransition(first.record, "user-b", Date.parse("2026-12-27T01:00:00Z"));
  assert.equal(replayOther.ok, false);
  assert.equal(replayOther.error, "code_already_redeemed");

  const audit = formatAdminAuditEntry({
    actorId: "admin-1",
    action: "redeem_code_batch_created",
    targetId: "batch-2026-12",
    metadata: { count: 20, token: "secret-xyz", email: "a@b.com", note: "ok" },
  });
  assert.equal(audit.ok, true);
  assert.equal(audit.entry.metadata.count, 20);
  assert.equal("token" in audit.entry.metadata, false);
  assert.equal("email" in audit.entry.metadata, false);

  assert.equal(verifyDeletionCascadeCoverage(["users", "sessions"], ["users"]).complete, false);
  assert.equal(verifyDeletionCascadeCoverage(["users", "sessions"], ["users", "sessions"]).complete, true);
});
