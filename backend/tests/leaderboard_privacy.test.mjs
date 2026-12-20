import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { handleRequest } from "../src/worker.mjs";
import { computeExpectedSignature, resetSecurityGuardStateForTests } from "../src/security_guard.mjs";
import {
  getLeaderboardCacheSizeForTests,
  seedLeaderboardCacheForTests,
} from "../src/leaderboard_privacy.mjs";

const SCHEMA_SQL = fs.readFileSync(
  path.resolve(process.cwd(), "backend/schema.sql"),
  "utf8"
);

function createSqliteD1(initSql = SCHEMA_SQL) {
  const sqlite = new DatabaseSync(":memory:");
  sqlite.exec(initSql);

  function wrapStmt(sql, params = []) {
    return {
      bind(...args) {
        return wrapStmt(sql, args);
      },
      async first() {
        const stmt = sqlite.prepare(sql);
        return stmt.get(...params) ?? null;
      },
      async all() {
        const stmt = sqlite.prepare(sql);
        return { results: stmt.all(...params) };
      },
      async run() {
        const stmt = sqlite.prepare(sql);
        const info = stmt.run(...params);
        return {
          success: true,
          meta: { changes: Number(info?.changes ?? 0) },
        };
      },
    };
  }

  return {
    sqlite,
    prepare(sql) {
      return wrapStmt(sql, []);
    },
  };
}

let nonceSeq = 1;
async function signedReq(method, pathAndQuery, { body = null, token = null, client = "pangyi-ios", env = {} } = {}) {
  const url = new URL(`https://pangyi-ios-api-dev.knm376870.workers.dev${pathAndQuery}`);
  const rawBody = body === null ? "" : JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const nonce = `aa${String(nonceSeq++).padStart(30, "0")}`;
  const sig = await computeExpectedSignature({
    method,
    pathname: url.pathname,
    timestamp,
    nonce,
    rawBody,
    env,
  });
  const headers = {
    "x-pangyi-client": client,
    "x-py-timestamp": timestamp,
    "x-py-nonce": nonce,
    "x-py-signature": sig,
  };
  if (body !== null) headers["content-type"] = "application/json";
  if (token) headers.authorization = `Bearer ${token}`;
  return new Request(url.toString(), {
    method,
    headers,
    body: body === null ? undefined : rawBody,
  });
}

test("P0 Leaderboard Privacy: all 12 mandatory scenarios with 3 independent synthetic accounts", async () => {
  resetSecurityGuardStateForTests();
  const db = createSqliteD1();
  const env = {
    DB: db,
    ENVIRONMENT: "dev",
    REQUIRE_CLIENT_SIGNATURE: "true",
    AUTH_JWT_SECRET: "test-jwt-secret-privacy-suite-003",
  };

  // Register 3 independent synthetic test accounts (A=iOS, B=Android, C=iOS)
  const regA = await (await handleRequest(await signedReq("POST", "/v1/arena/register", {
    body: { username: "priv_test_a", password: "PasswordA1!", displayName: "测试甲", platform: "ios", studyGoal: "cet4" },
    client: "pangyi-ios", env,
  }), env)).json();
  const regB = await (await handleRequest(await signedReq("POST", "/v1/arena/register", {
    body: { username: "priv_test_b", password: "PasswordB1!", displayName: "测试乙", platform: "android", studyGoal: "cet4" },
    client: "pangyi-android", env,
  }), env)).json();
  const regC = await (await handleRequest(await signedReq("POST", "/v1/arena/register", {
    body: { username: "priv_test_c", password: "PasswordC1!", displayName: "测试丙", platform: "ios", studyGoal: "cet4" },
    client: "pangyi-ios", env,
  }), env)).json();

  const tokA = regA.token;
  const tokB = regB.token;
  const tokC = regC.token;

  // Scenario 1: New users default to HIDDEN on BOTH leaderboards
  assert.equal(regA.user.leaderboardPublic, false);
  assert.equal(regA.user.isAnonymousOnBoard, true);
  assert.equal(regB.user.leaderboardPublic, false);
  assert.equal(regC.user.leaderboardPublic, false);

  // Submit scores & study time for all 3 accounts while still hidden
  await handleRequest(await signedReq("POST", "/v1/study/heartbeat", { body: { deltaSeconds: 300, activity: "review" }, token: tokA, client: "pangyi-ios", env }), env);
  await handleRequest(await signedReq("POST", "/v1/study/heartbeat", { body: { deltaSeconds: 240, activity: "flashcard" }, token: tokB, client: "pangyi-android", env }), env);
  await handleRequest(await signedReq("POST", "/v1/study/heartbeat", { body: { deltaSeconds: 180, activity: "reading" }, token: tokC, client: "pangyi-ios", env }), env);

  const subA = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/submit", { body: { score: 500, savedWords: 50, checkInDays: 5, streakDays: 3, platform: "ios" }, token: tokA, client: "pangyi-ios", env }), env)).json();
  const subB = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/submit", { body: { score: 400, savedWords: 40, checkInDays: 4, streakDays: 2, platform: "android" }, token: tokB, client: "pangyi-android", env }), env)).json();
  await handleRequest(await signedReq("POST", "/v1/leaderboard/submit", { body: { score: 300, savedWords: 30, checkInDays: 3, streakDays: 1, platform: "ios" }, token: tokC, client: "pangyi-ios", env }), env);

  // Hidden users get rank: null on submit, and ZERO entries on both boards
  assert.equal(subA.leaderboardPublic, false);
  assert.equal(subA.rank, null);
  assert.equal(subB.rank, null);

  for (const scope of ["today", "week", "month", "total", "league"]) {
    const arenaHidden = await (await handleRequest(await signedReq("GET", `/v1/arena/leaderboard?scope=${scope}&goal=all`, { token: tokB, client: "pangyi-android", env }), env)).json();
    assert.equal(arenaHidden.entries.length, 0, `Arena scope=${scope} must hide all default users`);
    assert.equal(arenaHidden.totalLearners, 0);
    assert.equal(arenaHidden.myEntry, null);
  }
  const cloudHidden = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/top", { body: { limit: 50 }, token: tokB, client: "pangyi-android", env }), env)).json();
  assert.equal(cloudHidden.entries.length, 0, "Cloud score leaderboard must hide all default users");
  assert.equal(cloudHidden.totalLearners, 0);
  assert.equal(cloudHidden.myRank, null);
  // Personal stats still preserved privately
  assert.equal(cloudHidden.myStats.score, 400);

  // Cheering a hidden user must return 404 (no existence leak)
  const cheerHidden = await handleRequest(await signedReq("POST", "/v1/arena/cheer", { body: { toUserId: regA.user.id, cheerType: "tea" }, token: tokB, client: "pangyi-android", env }), env);
  assert.equal(cheerHidden.status, 404);

  // Scenario 2: Explicit opt-in makes A & B visible on BOTH leaderboards (C stays hidden)
  assert.equal((await handleRequest(await signedReq("PATCH", "/v1/privacy/leaderboard", { body: { leaderboardPublic: true }, token: tokA, client: "pangyi-ios", env }), env)).status, 200);
  assert.equal((await handleRequest(await signedReq("PATCH", "/v1/privacy/leaderboard", { body: { leaderboardPublic: true }, token: tokB, client: "pangyi-android", env }), env)).status, 200);

  const arenaPublic = await (await handleRequest(await signedReq("GET", "/v1/arena/leaderboard?scope=today&goal=all", { token: tokA, client: "pangyi-ios", env }), env)).json();
  assert.equal(arenaPublic.entries.length, 2);
  assert.equal(arenaPublic.totalLearners, 2);
  assert.deepEqual(arenaPublic.entries.map((e) => e.userId), [regA.user.id, regB.user.id]);
  // Verify NO PII (email/username) leaked in public leaderboard entries
  assert.equal(arenaPublic.entries[0].email, undefined);
  assert.equal(arenaPublic.entries[0].username, undefined);

  const cloudPublic = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/top", { body: { limit: 50 }, token: tokA, client: "pangyi-ios", env }), env)).json();
  assert.equal(cloudPublic.entries.length, 2);
  assert.equal(cloudPublic.totalLearners, 2);
  assert.deepEqual(cloudPublic.entries.map((e) => e.userId), [regA.user.id, regB.user.id]);
  assert.equal(cloudPublic.myRank.rank, 1);

  // Scenario 3 & 5 & 9: iOS closes public visibility -> cache purged -> Android immediately sees A hidden on BOTH boards
  seedLeaderboardCacheForTests("stale-key", { entries: [regA.user.id] });
  assert.equal(getLeaderboardCacheSizeForTests(), 1);

  const hideA = await handleRequest(await signedReq("PATCH", "/v1/privacy/leaderboard", { body: { leaderboardPublic: false }, token: tokA, client: "pangyi-ios", env }), env);
  assert.equal(hideA.status, 200);
  assert.match(hideA.headers.get("cache-control") || "", /no-store/);
  assert.equal(getLeaderboardCacheSizeForTests(), 0, "Leaderboard cache must be cleared immediately on toggle");

  const arenaSeenByAndroid = await (await handleRequest(await signedReq("GET", "/v1/arena/leaderboard?scope=today&goal=all", { token: tokB, client: "pangyi-android", env }), env)).json();
  assert.equal(arenaSeenByAndroid.entries.length, 1);
  assert.equal(arenaSeenByAndroid.entries[0].userId, regB.user.id);
  assert.equal(arenaSeenByAndroid.entries[0].rank, 1);

  const cloudSeenByAndroid = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/top", { body: { limit: 50 }, token: tokB, client: "pangyi-android", env }), env)).json();
  assert.equal(cloudSeenByAndroid.entries.length, 1);
  assert.equal(cloudSeenByAndroid.entries[0].userId, regB.user.id);
  assert.equal(cloudSeenByAndroid.entries[0].rank, 1);

  // Scenario 4: Continuing to study while hidden still increments personal records & score
  const hbHiddenA = await (await handleRequest(await signedReq("POST", "/v1/study/heartbeat", { body: { deltaSeconds: 120, activity: "review" }, token: tokA, client: "pangyi-ios", env }), env)).json();
  assert.equal(hbHiddenA.stats.todaySeconds, 420);
  const subHiddenA = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/submit", { body: { score: 999, savedWords: 80, checkInDays: 8, streakDays: 4, platform: "ios" }, token: tokA, client: "pangyi-ios", env }), env)).json();
  assert.equal(subHiddenA.score, 999);
  assert.equal(subHiddenA.rank, null);

  // Scenario 6: Android closes public visibility -> iOS sees B hidden on BOTH boards
  assert.equal((await handleRequest(await signedReq("PATCH", "/v1/privacy/leaderboard", { body: { leaderboardPublic: false }, token: tokB, client: "pangyi-android", env }), env)).status, 200);
  const arenaSeenByIos = await (await handleRequest(await signedReq("GET", "/v1/arena/leaderboard?scope=total&goal=all", { token: tokA, client: "pangyi-ios", env }), env)).json();
  assert.equal(arenaSeenByIos.entries.length, 0);
  const cloudSeenByIos = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/top", { body: { limit: 50 }, token: tokA, client: "pangyi-ios", env }), env)).json();
  assert.equal(cloudSeenByIos.entries.length, 0);

  // Scenario 10: Logout and re-login preserves privacy setting consistently
  assert.equal((await handleRequest(await signedReq("PATCH", "/v1/privacy/leaderboard", { body: { leaderboardPublic: true }, token: tokB, client: "pangyi-android", env }), env)).status, 200);
  assert.equal((await handleRequest(await signedReq("POST", "/v1/arena/logout", { body: {}, token: tokB, client: "pangyi-android", env }), env)).status, 200);
  const reloginB = await (await handleRequest(await signedReq("POST", "/v1/arena/login", { body: { identifier: "priv_test_b", password: "PasswordB1!", platform: "ios" }, client: "pangyi-ios", env }), env)).json();
  assert.equal(reloginB.user.leaderboardPublic, true);
  assert.equal(reloginB.user.isAnonymousOnBoard, false);

  // Scenario 11: Legacy client sending `isAnonymousOnBoard: false` without explicit `leaderboardPublic: true` CANNOT bypass default-hidden rule
  const legacyBypass = await (await handleRequest(await signedReq("PATCH", "/v1/arena/profile", {
    body: { displayName: "测试丙改名", isAnonymousOnBoard: false },
    token: tokC,
    client: "pangyi-ios-legacy",
    env,
  }), env)).json();
  assert.equal(legacyBypass.user.leaderboardPublic, false, "Legacy client cannot auto-enable public leaderboard without explicit leaderboardPublic: true");
  assert.equal(legacyBypass.user.isAnonymousOnBoard, true);

  // Scenario 12: Account deletion removes user from BOTH leaderboards & invalidates JWT immediately
  const delB = await handleRequest(await signedReq("DELETE", "/v1/arena/account", { token: reloginB.token, client: "pangyi-ios", env }), env);
  assert.equal(delB.status, 200);
  const afterDelArena = await (await handleRequest(await signedReq("GET", "/v1/arena/leaderboard?scope=today&goal=all", { token: tokA, client: "pangyi-ios", env }), env)).json();
  assert.equal(afterDelArena.entries.length, 0);
  const afterDelCloud = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/top", { body: { limit: 50 }, token: tokA, client: "pangyi-ios", env }), env)).json();
  assert.equal(afterDelCloud.entries.length, 0);
  const deletedTokenMe = await handleRequest(await signedReq("GET", "/v1/arena/me", { token: reloginB.token, client: "pangyi-ios", env }), env);
  assert.equal(deletedTokenMe.status, 401, "Deleted user JWT must be rejected immediately");
});

test("P0 Leaderboard Privacy: legacy accounts without opt-in & DB privacy read failures fail closed (hidden)", async () => {
  resetSecurityGuardStateForTests();
  // Scenario 7: Legacy account created before migration (is_anonymous_on_board=0, leaderboard_public=0) defaults to HIDDEN
  const db = createSqliteD1();
  const nowIso = new Date().toISOString();
  db.sqlite.exec(`
    INSERT INTO users (id, username, display_name, password_hash, password_salt, platform, is_anonymous_on_board, leaderboard_public, created_at, updated_at)
    VALUES ('u_legacy_1', 'legacy_user', '历史老用户', '00', '00', 'ios', 0, 0, '${nowIso}', '${nowIso}');
    INSERT INTO leaderboard_scores (user_id, display_name, platform, score, saved_words, check_in_days, streak_days, updated_at)
    VALUES ('u_legacy_1', '历史老用户', 'ios', 8888, 500, 100, 50, '${nowIso}');
    INSERT INTO study_time_daily (user_id, day_utc, focus_seconds, sessions_count, words_reviewed, updated_at)
    VALUES ('u_legacy_1', '${nowIso.slice(0, 10)}', 3600, 5, 100, '${nowIso}');
  `);
  const env = { DB: db, ENVIRONMENT: "dev", REQUIRE_CLIENT_SIGNATURE: "true" };

  const legacyArena = await (await handleRequest(await signedReq("GET", "/v1/arena/leaderboard?scope=today", { env }), env)).json();
  assert.equal(legacyArena.entries.length, 0, "Legacy account without explicit leaderboard_public=1 must remain hidden");
  const legacyCloud = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/top", { body: { limit: 50 }, env }), env)).json();
  assert.equal(legacyCloud.entries.length, 0, "Legacy account must remain hidden on cloud score board");

  // Scenario 8: Privacy config read failure (broken/unmigrated DB) fails closed -> returns 0 entries
  const brokenDb = {
    prepare() {
      return {
        bind() { return this; },
        async first() { throw new Error("no such column: leaderboard_public"); },
        async all() { throw new Error("no such column: leaderboard_public"); },
        async run() { throw new Error("no such column: leaderboard_public"); },
      };
    },
  };
  const brokenEnv = { DB: brokenDb, ENVIRONMENT: "dev", REQUIRE_CLIENT_SIGNATURE: "true" };
  const failClosedArena = await (await handleRequest(await signedReq("GET", "/v1/arena/leaderboard?scope=today", { env: brokenEnv }), brokenEnv)).json();
  assert.equal(failClosedArena.entries.length, 0);
  assert.equal(failClosedArena.privacyDegraded, true);

  const failClosedCloud = await (await handleRequest(await signedReq("POST", "/v1/leaderboard/top", { body: { limit: 50 }, env: brokenEnv }), brokenEnv)).json();
  assert.equal(failClosedCloud.entries.length, 0);
  assert.equal(failClosedCloud.privacyDegraded, true);
});
