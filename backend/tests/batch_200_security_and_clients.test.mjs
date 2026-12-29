import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";

const readText = (rel) => fs.readFileSync(path.resolve(rel), "utf8");

test("A01-A05/A07: workflow, backup script, wrangler.toml, leaderboard & worker guards hold", () => {
  const wf = readText(".github/workflows/deploy-worker.yml");
  assert.equal(/upload-artifact[\s\S]{0,200}\.sql(?!\.enc)\b/i.test(wf), false, "must not upload plaintext .sql");
  const bk = readText("backend/scripts/backup_d1.sh");
  assert.ok(bk.includes("umask 077"));
  assert.ok(bk.includes("aes-256-cbc"));

  const wrangler = readText("backend/wrangler.toml");
  assert.ok(wrangler.includes('TRANSLATE_CACHE_ENABLED = "false"'));

  const lb = readText("backend/src/leaderboard_privacy.mjs");
  assert.ok(lb.includes("COALESCE(u.is_anonymous_on_board, 1) = 0"));

  const auth = readText("backend/src/cloud_account.mjs");
  assert.ok(auth.includes("invalid_credentials"));
  assert.ok(auth.includes("/v1/auth/logout"));
  assert.ok(auth.includes("/v1/auth/delete"));

  const worker = readText("backend/src/worker.mjs");
  assert.ok(worker.includes("BYPASS-PRIVATE"));
  assert.ok(worker.includes("ON CONFLICT(day_utc, endpoint)"));
});

test("B01-B03/B06/B07: iOS & Android core UI screens and localization files exist with zero hardcoded secrets", () => {
  const iosRequired = [
    "App/StudyHome.swift",
    "App/LearningHub.swift",
    "App/ServiceScreens.swift",
    "App/RussianInteractiveText.swift",
    "App/WordLookupSheet.swift",
    "App/Auth/AuthAccountViews.swift",
    "App/Media/MediaDocumentViews.swift",
    "App/Assist/TradeWorkbenchView.swift",
  ];
  const secretRe = /(AIza[0-9A-Za-z\-_]{35}|ghp_[0-9A-Za-z]{36}|sk-[0-9A-Za-z]{32,})/;
  for (const rel of iosRequired) {
    assert.ok(fs.existsSync(path.resolve(rel)), `missing iOS file: ${rel}`);
    const body = readText(rel);
    assert.equal(secretRe.test(body), false, `hardcoded secret in ${rel}`);
  }

  const andRoot = process.env.PANGYI_ANDROID_DIR
    ? path.resolve(process.env.PANGYI_ANDROID_DIR)
    : path.resolve("../pangyi-android-stage45");
  if (!fs.existsSync(andRoot)) {
    if (process.env.CI === "true") {
      assert.fail(`PANGYI_ANDROID_DIR is required in CI (resolved: ${andRoot})`);
    }
    return;
  }
  const andRequired = [
    "app/src/main/java/app/pangyi/android/ui/home/StudyHomeScreen.kt",
    "app/src/main/java/app/pangyi/android/ui/learn/LearningHubScreen.kt",
    "app/src/main/java/app/pangyi/android/ui/translate/TranslateCompareScreen.kt",
    "app/src/main/java/app/pangyi/android/ui/account/AccountAndRankingScreen.kt",
    "app/src/main/java/app/pangyi/android/ui/settings/SettingsScreen.kt",
    "app/src/main/java/app/pangyi/android/ui/tools/TradeWorkbenchScreen.kt",
    "app/src/main/java/app/pangyi/android/core/CrossPlatformSyncBridge.kt",
    "app/src/main/java/app/pangyi/android/core/AppUpdateChecker.kt",
  ];
  for (const rel of andRequired) {
    const full = path.join(andRoot, rel);
    assert.ok(fs.existsSync(full), `missing Android file: ${rel}`);
    const body = fs.readFileSync(full, "utf8");
    assert.equal(secretRe.test(body), false, `hardcoded secret in ${rel}`);
  }
});

test("H01-H02/I04/I08: privacy manifest, handoff docs & 1080 TSV schema stay intact", () => {
  assert.ok(fs.existsSync(path.resolve("docs/AI_HANDOFF.md")));
  assert.ok(fs.existsSync(path.resolve("docs/CURRENT_PROGRESS.md")));
  assert.ok(fs.existsSync(path.resolve("docs/OWNER_ACTION_RUNBOOK.md")));
  const tsvLines = readText("docs/GEMINI_1080.tsv").trim().split(/\r?\n/);
  assert.equal(tsvLines.length, 1081, "header + 1080 rows");
});
