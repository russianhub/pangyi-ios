import assert from "node:assert/strict";
import crypto from "node:crypto";
import { computeExpectedSignature } from "../src/security_guard.mjs";

const baseUrl = (process.argv[2] || process.env.DEV_WORKER_URL || "").replace(/\/+$/, "");
if (!baseUrl || !baseUrl.startsWith("https://")) {
  console.error("Usage: node backend/scripts/e2e_live_dev_smoke.mjs https://pangyi-ios-api-dev.<subdomain>.workers.dev");
  process.exit(1);
}

async function signedReq(method, pathAndQuery, bodyObj = null, token = null, client = "pangyi-ios") {
  const url = new URL(`${baseUrl}${pathAndQuery}`);
  const rawBody = bodyObj === null ? "" : JSON.stringify(bodyObj);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const nonce = crypto.randomBytes(16).toString("hex");
  const signature = await computeExpectedSignature({
    method,
    pathname: url.pathname,
    timestamp,
    nonce,
    rawBody,
  });
  const headers = {
    "X-Pangyi-Client": client,
    "X-Pangyi-Key-Id": "v1",
    "X-PY-Timestamp": timestamp,
    "X-PY-Nonce": nonce,
    "X-PY-Signature": signature,
  };
  if (bodyObj !== null) headers["Content-Type"] = "application/json";
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(url.toString(), {
    method,
    headers,
    body: bodyObj === null ? undefined : rawBody,
  });
  const text = await res.text();
  let json = null;
  try { json = JSON.parse(text); } catch { /* ignore */ }
  return { status: res.status, json, text };
}

async function signedPost(pathname, bodyObj, token = null, client = "pangyi-ios") {
  const rawBody = JSON.stringify(bodyObj ?? {});
  const timestamp = String(Math.floor(Date.now() / 1000));
  const nonce = crypto.randomBytes(16).toString("hex");
  const signature = await computeExpectedSignature({
    method: "POST",
    pathname,
    timestamp,
    nonce,
    rawBody,
  });
  const headers = {
    "Content-Type": "application/json",
    "X-Pangyi-Client": client,
    "X-Pangyi-Key-Id": "v1",
    "X-PY-Timestamp": timestamp,
    "X-PY-Nonce": nonce,
    "X-PY-Signature": signature,
  };
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(`${baseUrl}${pathname}`, {
    method: "POST",
    headers,
    body: rawBody,
  });
  const text = await res.text();
  let json = null;
  try { json = JSON.parse(text); } catch { /* ignore */ }
  return { status: res.status, json, text };
}

async function main() {
  console.log(`Running Live Dev E2E Smoke against ${baseUrl}`);

  // 1. Health check
  const healthRes = await fetch(`${baseUrl}/v1/health`);
  const health = await healthRes.json();
  assert.equal(healthRes.status, 200, "GET /v1/health should return 200");
  assert.equal(health.ok, true);
  console.log("1. /v1/health OK:", JSON.stringify(health));

  // 2. Unsigned request must be rejected when signature enforcement is active
  const unsignedRes = await fetch(`${baseUrl}/v1/arena/login`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ identifier: "nobody", password: "invalid" }),
  });
  const unsignedJson = await unsignedRes.json().catch(() => ({}));
  assert.equal(unsignedRes.status, 401, "Unsigned request must be rejected with 401");
  assert.equal(unsignedJson.error, "invalid_client_signature", `Expected invalid_client_signature, got ${JSON.stringify(unsignedJson)}`);
  console.log("2. PY-HMAC-V1 unsigned guard OK (401)");

  // 3. Register on iOS
  const suffix = crypto.randomBytes(4).toString("hex");
  const username = `e2e_${suffix}`;
  const password = `PyTest_${suffix}!`;
  const reg = await signedPost("/v1/arena/register", {
    username,
    password,
    displayName: `E2E_${suffix}`,
    avatarId: "cosmonaut",
    studyGoal: "cet4",
    platform: "ios",
  }, null, "pangyi-ios");
  assert.equal(reg.status, 201, `iOS register failed: ${reg.status} ${reg.text}`);
  const iosToken = reg.json.token;
  assert.ok(iosToken, "iOS register should return JWT token");
  console.log("3. iOS register OK:", reg.json.user.username);

  // 4. Login same account on Android
  const login = await signedPost("/v1/arena/login", {
    identifier: username,
    password,
    platform: "android",
  }, null, "pangyi-android");
  assert.equal(login.status, 200, `Android login failed: ${login.status} ${login.text}`);
  const androidToken = login.json.token;
  assert.equal(login.json.user.id, reg.json.user.id);
  console.log("4. Android login same account OK:", login.json.user.id);

  // 5. Study heartbeat + Leaderboard
  const hb = await signedPost("/v1/study/heartbeat", {
    deltaSeconds: 60,
    activity: "review",
  }, iosToken, "pangyi-ios");
  assert.equal(hb.status, 200, `Heartbeat failed: ${hb.status} ${hb.text}`);

  // 5. P0 Privacy verification: new user defaults to hidden on BOTH boards -> explicit opt-in -> visible -> hide -> hidden
  assert.equal(reg.json.user.leaderboardPublic, false, "New user must default to leaderboardPublic=false");
  const lbSubHidden = await signedPost("/v1/leaderboard/submit", {
    score: 180,
    savedWords: 12,
    checkInDays: 5,
    streakDays: 3,
    displayName: `E2E_${suffix}`,
    platform: "android",
  }, androidToken, "pangyi-android");
  assert.equal(lbSubHidden.status, 200, `Leaderboard submit failed: ${lbSubHidden.status} ${lbSubHidden.text}`);
  assert.equal(lbSubHidden.json.rank, null, "Hidden user must not receive public rank");

  const topHidden = await signedPost("/v1/leaderboard/top", { limit: 50 }, iosToken, "pangyi-ios");
  assert.equal(topHidden.status, 200);
  assert.equal(topHidden.json.entries.some((e) => e.userId === reg.json.user.id), false, "Default-hidden user must not appear on cloud score board");
  const arenaHidden = await signedReq("GET", "/v1/arena/leaderboard?scope=today&goal=all", null, androidToken, "pangyi-android");
  assert.equal(arenaHidden.status, 200);
  assert.equal(arenaHidden.json.entries.some((e) => e.userId === reg.json.user.id), false, "Default-hidden user must not appear on study arena board");

  // Explicitly opt in on iOS -> visible on BOTH boards from Android
  const optIn = await signedReq("PATCH", "/v1/privacy/leaderboard", { leaderboardPublic: true }, iosToken, "pangyi-ios");
  assert.equal(optIn.status, 200);
  assert.equal(optIn.json.leaderboardPublic, true);

  const topVisible = await signedPost("/v1/leaderboard/top", { limit: 50 }, androidToken, "pangyi-android");
  assert.equal(topVisible.json.entries.some((e) => e.userId === reg.json.user.id), true, "Opted-in user must appear on cloud score board");
  const arenaVisible = await signedReq("GET", "/v1/arena/leaderboard?scope=today&goal=all", null, androidToken, "pangyi-android");
  assert.equal(arenaVisible.json.entries.some((e) => e.userId === reg.json.user.id), true, "Opted-in user must appear on study arena board");

  // Hide on Android -> immediately hidden on BOTH boards from iOS
  const hideRes = await signedReq("PATCH", "/v1/privacy/leaderboard", { leaderboardPublic: false }, androidToken, "pangyi-android");
  assert.equal(hideRes.status, 200);
  assert.equal(hideRes.json.leaderboardPublic, false);
  const topReHidden = await signedPost("/v1/leaderboard/top", { limit: 50 }, iosToken, "pangyi-ios");
  assert.equal(topReHidden.json.entries.some((e) => e.userId === reg.json.user.id), false, "Re-hidden user must disappear from cloud score board");
  const arenaReHidden = await signedReq("GET", "/v1/arena/leaderboard?scope=today&goal=all", null, iosToken, "pangyi-ios");
  assert.equal(arenaReHidden.json.entries.some((e) => e.userId === reg.json.user.id), false, "Re-hidden user must disappear from study arena board");
  console.log("5. P0 Unified Leaderboard Privacy (default hidden -> opt-in -> cross-platform hide) OK!");

  // 6. 8-domain Sync v2 push (iOS) -> idempotency dedup -> 409 conflict -> Android pull & merged push
  const nowISO = new Date().toISOString();
  const payloadV2Ios = {
    schemaVersion: 2,
    platform: "ios",
    generatedAtISO: nowISO,
    profile: { displayName: `E2E_${suffix}`, avatarId: "cosmonaut", studyGoal: "cet4", mottoRu: "Век живи́ — век учи́сь", isAnonymousOnBoard: false, updatedAtISO: nowISO },
    savedWords: [{ id: "w_mir", lemma: "мир", stress: "ми́р", gloss: "世界", stage: 2, nextReviewEpochDay: 20500, correctCount: 4, wrongCount: 1, updatedAtISO: nowISO }],
    favoriteSentences: [{ id: "s_1", russianText: "Привет, мир!", stressedText: "Приве́т, ми́р!", chineseMeaning: "你好世界", contextSentence: "", updatedAtISO: nowISO }],
    wordbookProgress: { cet4: { bookId: "cet4", learnedIds: ["1", "2"], masteredIds: ["1"], lastIndex: 2, updatedAtISO: nowISO } },
    examWrongIds: ["q_101"],
    examScores: [{ examId: "trki1", score: 88, total: 100, completedAtISO: nowISO }],
    readingProgress: { art_1: { articleId: "art_1", percent: 60, completed: false, updatedAtISO: nowISO } },
    readingNotes: [{ id: "n_1", articleId: "art_1", quote: "дом", note: "house", updatedAtISO: nowISO }],
    studyHeatmap: { "20500": 4 },
    checkInDates: ["2026-12-20"],
    focusDailySeconds: { "2026-12-20": 600 },
    focusTotalSeconds: 600,
    unlockedAchievements: ["first_word"],
    recentSearches: ["мир"],
    goals: { dailyReviewGoal: 20, ebbinghausIntensity: "STANDARD", leaderboardScore: 180, updatedAtISO: nowISO },
    tombstones: { vocab: [], sentences: [], notes: [], examWrong: [] },
  };
  const idemKey = `e2e-ios-${suffix}`;
  const push1 = await signedPost("/v1/sync/push", {
    payloadJson: JSON.stringify(payloadV2Ios),
    schemaVersion: 2,
    platform: "ios",
    baseRevision: 0,
    idempotencyKey: idemKey,
    deviceId: "ios_e2e_dev",
    clientUpdatedAt: nowISO,
  }, iosToken, "pangyi-ios");
  assert.equal(push1.status, 200, `iOS Sync v2 push failed: ${push1.status} ${push1.text}`);
  assert.equal(push1.json.revision, 1);

  // Idempotent duplicate push
  const pushDup = await signedPost("/v1/sync/push", {
    payloadJson: JSON.stringify(payloadV2Ios),
    schemaVersion: 2,
    platform: "ios",
    baseRevision: 0,
    idempotencyKey: idemKey,
    deviceId: "ios_e2e_dev",
    clientUpdatedAt: nowISO,
  }, iosToken, "pangyi-ios");
  assert.equal(pushDup.status, 200);
  assert.equal(pushDup.json.deduplicated, true);

  // Android stale baseRevision=0 -> must return 409 sync_conflict
  const pushConflict = await signedPost("/v1/sync/push", {
    payloadJson: JSON.stringify({ ...payloadV2Ios, platform: "android" }),
    schemaVersion: 2,
    platform: "android",
    baseRevision: 0,
    idempotencyKey: `e2e-android-stale-${suffix}`,
    deviceId: "android_e2e_dev",
    clientUpdatedAt: nowISO,
  }, androidToken, "pangyi-android");
  assert.equal(pushConflict.status, 409, `Expected 409 sync_conflict, got ${pushConflict.status}`);
  assert.equal(pushConflict.json.error, "sync_conflict");
  assert.equal(pushConflict.json.serverRevision, 1);

  // Android pulls, merges, pushes with baseRevision=1
  const pullAndroid = await signedPost("/v1/sync/pull", {}, androidToken, "pangyi-android");
  assert.equal(pullAndroid.status, 200);
  assert.equal(pullAndroid.json.found, true);
  assert.equal(pullAndroid.json.revision, 1);
  const parsed = JSON.parse(pullAndroid.json.payloadJson);
  assert.equal(parsed.savedWords[0].lemma, "мир");

  const pushAndroid = await signedPost("/v1/sync/push", {
    payloadJson: JSON.stringify({ ...parsed, platform: "android", unlockedAchievements: ["first_word", "cross_platform"] }),
    schemaVersion: 2,
    platform: "android",
    baseRevision: 1,
    idempotencyKey: `e2e-android-merged-${suffix}`,
    deviceId: "android_e2e_dev",
    clientUpdatedAt: new Date().toISOString(),
  }, androidToken, "pangyi-android");
  assert.equal(pushAndroid.status, 200);
  assert.equal(pushAndroid.json.revision, 2);
  console.log("6. 8-domain Sync v2 (iOS -> Android, idempotency, 409 conflict, merged push) OK!");

  // 6b. Cross-platform Commercialization & Billing E2E (catalog -> free entitlement -> iOS StoreKit sync -> Android inherits Pro -> invalid redeem 404)
  assert.equal(health.billingEnabled, true, "GET /v1/health should advertise billingEnabled=true");
  const catalogRes = await signedReq("GET", "/v1/billing/catalog", null, null, "pangyi-ios");
  assert.equal(catalogRes.status, 200, `Billing catalog failed: ${catalogRes.status} ${catalogRes.text}`);
  assert.equal(catalogRes.json.iosProducts.length, 3);

  const freeEnt = await signedReq("GET", "/v1/billing/entitlement", null, androidToken, "pangyi-android");
  assert.equal(freeEnt.status, 200, `Free entitlement failed: ${freeEnt.status} ${freeEnt.text}`);
  assert.equal(freeEnt.json.tier, "free");
  assert.equal(freeEnt.json.isPro, false);

  const iosSyncPro = await signedPost("/v1/billing/ios/sync", {
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: `e2e_tx_${suffix}`,
    originalTransactionId: `e2e_tx_${suffix}`,
    bundleId: "com.russianhub.pangyi.ios",
    environment: "sandbox",
    purchasedAt: new Date().toISOString(),
  }, iosToken, "pangyi-ios");
  assert.equal(iosSyncPro.status, 200, `iOS StoreKit sync failed: ${iosSyncPro.status} ${iosSyncPro.text}`);
  assert.equal(iosSyncPro.json.entitlement.isPro, true);

  const androidProEnt = await signedReq("GET", "/v1/billing/entitlement", null, androidToken, "pangyi-android");
  assert.equal(androidProEnt.status, 200);
  assert.equal(androidProEnt.json.isPro, true, "Android must immediately inherit Pro synced from iOS");
  assert.equal(androidProEnt.json.quota.translateLimit, 100);

  const badRedeem = await signedPost("/v1/billing/redeem", {
    code: "PY-ZZZZ-ZZZZ-ZZZZ",
    platform: "android",
  }, androidToken, "pangyi-android");
  assert.equal(badRedeem.status, 404, `Invalid redeem code must return 404, got ${badRedeem.status}`);
  console.log("6b. Cross-platform Commercialization (catalog, StoreKit sync -> Android Pro, redeem guard) OK!");

  // 7. Logout & Account Deletion cleanup (keeps dev DB clean & verifies DELETE /v1/arena/account)
  const logoutRes = await signedPost("/v1/arena/logout", {}, androidToken, "pangyi-android");
  assert.equal(logoutRes.status, 200);
  assert.equal(logoutRes.json.ok, true);
  const delRes = await signedReq("DELETE", "/v1/arena/account", null, iosToken, "pangyi-ios");
  assert.equal(delRes.status, 200, `Account deletion failed: ${delRes.status} ${delRes.text}`);
  assert.equal(delRes.json.deleted, true);
  const afterDelMe = await signedReq("GET", "/v1/arena/me", null, iosToken, "pangyi-ios");
  assert.equal(afterDelMe.status, 401, "Deleted account JWT must be invalidated");
  console.log("7. /v1/arena/logout & DELETE /v1/arena/account OK!");
  console.log("ALL LIVE DEV E2E CHECKS PASSED!");
}

main().catch((err) => {
  console.error("LIVE DEV E2E FAILED:", err);
  process.exit(1);
});
