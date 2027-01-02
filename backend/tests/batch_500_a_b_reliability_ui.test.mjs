import test from "node:test";
import assert from "node:assert/strict";

import {
  verifyReleaseEnvironmentGuard,
  evaluateTranslateBudgetGuard,
  evaluateSessionAccess,
  buildHomeFirstScreenModel,
  pushRecentSearchHistory,
  buildUserDataExportPackage,
} from "../src/reliability_and_ui_state_engine.mjs";

test("A01/A04/A08: release guard blocks plaintext SQL, placeholder/colliding DB IDs & bad semver", () => {
  const bad = verifyReleaseEnvironmentGuard({
    devDbId: "00000000-0000-0000-0000-000000000000",
    prodDbId: "5813dde1-5b77-42c3-9304-b465d8afc850",
    cacheEnabled: true,
    plaintextBackupUpload: true,
    iosVersion: "bad",
  });
  assert.equal(bad.ok, false);
  assert.ok(bad.errors.includes("plaintext_backup_upload_forbidden"));
  assert.ok(bad.errors.includes("translation_cache_must_default_false"));
  assert.ok(bad.errors.includes("placeholder_dev_db_id"));

  const ok = verifyReleaseEnvironmentGuard({
    devDbId: "dev-real-uuid-1234",
    prodDbId: "5813dde1-5b77-42c3-9304-b465d8afc850",
    cacheEnabled: false,
    plaintextBackupUpload: false,
    iosVersion: "3.9.2",
    androidVersion: "3.9.2",
  });
  assert.equal(ok.ok, true);
});

test("A05/A07: session expiry/revocation & translate budget circuit breaker with exponential backoff", () => {
  const now = Date.parse("2026-12-28T00:00:00Z");
  assert.equal(evaluateSessionAccess({ sessionExists: true, sessionRevoked: true, expiresAtIso: "2027-01-01T00:00:00Z", nowMs: now }).valid, false);
  assert.equal(evaluateSessionAccess({ sessionExists: true, sessionRevoked: false, expiresAtIso: "2026-12-27T00:00:00Z", nowMs: now }).valid, false);
  assert.equal(evaluateSessionAccess({ sessionExists: true, sessionRevoked: false, expiresAtIso: "2027-01-01T00:00:00Z", nowMs: now }).valid, true);

  assert.equal(evaluateTranslateBudgetGuard({ userTier: "free", userUsedToday: 10, globalUsedToday: 50 }).status, 429);
  assert.equal(evaluateTranslateBudgetGuard({ userTier: "pro", userUsedToday: 5, globalUsedToday: 300 }).status, 429);
  const ok = evaluateTranslateBudgetGuard({ userTier: "pro", userUsedToday: 5, globalUsedToday: 50, retryAttempt: 2 });
  assert.equal(ok.allowed, true);
  assert.equal(ok.retryDelayMs, 800);
});

test("B01/B02/B05/B07: home model, deduplicated recent search & credential-free data export", () => {
  const home = buildHomeFirstScreenModel({ dueReviews: 12, completedToday: 15, dailyGoal: 10, streakDays: 5, lastModuleId: "grammar" });
  assert.equal(home.progressPct, 100);
  assert.equal(home.goalReached, true);
  assert.equal(home.resumeModuleId, "grammar");

  const hist = pushRecentSearchHistory(["Книга", "дом"], "книга", 2);
  assert.deepEqual(hist, ["книга", "дом"]);

  const pkg = buildUserDataExportPackage({
    favorites: [{ word: "дом" }],
    authToken: "secret-token",
    passwordHash: "pbkdf2$hash",
  });
  assert.equal(pkg.containsCredentials, false);
  assert.equal("authToken" in pkg, false);
  assert.equal("passwordHash" in pkg, false);
  assert.equal(pkg.counts.favorites, 1);
});
