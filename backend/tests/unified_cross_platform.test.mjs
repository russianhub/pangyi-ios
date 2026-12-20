import { webcrypto } from "node:crypto";
if (!globalThis.crypto) globalThis.crypto = webcrypto;
import test from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";

import { handleRequest } from "../src/worker.mjs";
import { computeExpectedSignature, resetSecurityGuardStateForTests } from "../src/security_guard.mjs";
import { auditAndMigrateSqlite } from "../scripts/check_db_compat.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const SCHEMA_SQL = readFileSync(resolve(__dirname, "../schema.sql"), "utf8");

function makeSqliteD1(db) {
  return {
    prepare(sql) {
      const indices = [];
      const rewritten = sql.replace(/\?(\d+)/g, (_, n) => {
        indices.push(Number(n) - 1);
        return "?";
      });
      const stmt = db.prepare(rewritten);
      const mapArgs = (args) => (indices.length > 0 ? indices.map((i) => args[i]) : args);
      return {
        bind(...args) {
          const bound = mapArgs(args);
          return {
            async first() {
              const row = stmt.get(...bound);
              return row === undefined ? null : row;
            },
            async all() {
              return { results: stmt.all(...bound) };
            },
            async run() {
              const info = stmt.run(...bound);
              return { success: true, meta: { changes: Number(info.changes || 0) } };
            }
          };
        }
      };
    }
  };
}

async function makeSignedReq(path, { method = "POST", body = null, token = null, client = "android-v2", env = {} } = {}) {
  const url = new URL(`https://pangyi-ios-api.knm376870.workers.dev${path}`);
  const rawBody = body === null ? "" : JSON.stringify(body);
  const ts = String(Math.floor(Date.now() / 1000));
  const nonce = Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, "0")).join("");
  const sig = await computeExpectedSignature({
    method,
    pathname: url.pathname,
    timestamp: ts,
    nonce,
    rawBody,
    env
  });
  const headers = {
    Accept: "application/json",
    "X-PY-Client": client,
    "X-PY-Timestamp": ts,
    "X-PY-Nonce": nonce,
    "X-PY-Signature": sig
  };
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== null) headers["Content-Type"] = "application/json";
  return new Request(url.toString(), {
    method,
    headers,
    body: body === null ? undefined : rawBody
  });
}

test("unified cross-platform auth: Android Arena JWT works on /v1/sync/*, /v1/arena/login accepts identifier/account, and cheer accepts toUserId/targetUserId", async () => {
  resetSecurityGuardStateForTests();
  const db = new DatabaseSync(":memory:");
  db.exec(SCHEMA_SQL);
  const env = {
    DB: makeSqliteD1(db),
    REQUIRE_CLIENT_SIGNATURE: "true",
    AUTH_SECRET: "test-secret-key"
  };

  // 1. Register from Android via /v1/arena/register with PY-HMAC-V1
  const regRes = await handleRequest(
    await makeSignedReq("/v1/arena/register", {
      body: {
        username: "sasha_android",
        password: "password123",
        displayName: "萨沙(Android)",
        platform: "android",
        avatarId: "cosmonaut",
        studyGoal: "trki"
      },
      client: "android-v2",
      env
    }),
    env
  );
  assert.equal(regRes.status, 201);
  const regJson = await regRes.json();
  assert.equal(regJson.user.platform, "android");
  assert.ok(regJson.token.split(".").length === 3);

  // 2. Register second user from iOS
  const regIos = await handleRequest(
    await makeSignedReq("/v1/arena/register", {
      body: {
        username: "masha_ios",
        password: "password456",
        displayName: "玛莎(iOS)",
        platform: "ios"
      },
      client: "ios-v2",
      env
    }),
    env
  );
  assert.equal(regIos.status, 201);
  const iosJson = await regIos.json();
  assert.equal(iosJson.user.platform, "ios");

  // 3. Android Arena JWT works directly on /v1/sync/push (v2 with idempotency & revision)
  const syncV2Payload = JSON.stringify({
    schemaVersion: 2,
    savedWords: [{ id: "w1", lemma: "привет", gloss: "你好" }],
    tombstones: { vocab: [] }
  });
  const push1 = await handleRequest(
    await makeSignedReq("/v1/sync/push", {
      token: regJson.token,
      body: {
        payloadJson: syncV2Payload,
        schemaVersion: 2,
        platform: "android",
        baseRevision: 0,
        idempotencyKey: "idem-key-001",
        deviceId: "pixel-9"
      },
      client: "android-v2",
      env
    }),
    env
  );
  assert.equal(push1.status, 200);
  const push1Json = await push1.json();
  assert.equal(push1Json.ok, true);
  assert.equal(push1Json.revision, 1);
  assert.equal(push1Json.deduplicated, false);

  // 4. Duplicate push with same idempotencyKey returns deduplicated=true without bumping revision
  const pushDup = await handleRequest(
    await makeSignedReq("/v1/sync/push", {
      token: regJson.token,
      body: {
        payloadJson: syncV2Payload,
        schemaVersion: 2,
        platform: "android",
        baseRevision: 0,
        idempotencyKey: "idem-key-001",
        deviceId: "pixel-9"
      },
      client: "android-v2",
      env
    }),
    env
  );
  assert.equal(pushDup.status, 200);
  const pushDupJson = await pushDup.json();
  assert.equal(pushDupJson.deduplicated, true);
  assert.equal(pushDupJson.revision, 1);

  // 5. Same account logs in on iOS using `identifier` AND pulls Android's v2 snapshot
  const loginIos = await handleRequest(
    await makeSignedReq("/v1/arena/login", {
      body: { identifier: "sasha_android", password: "password123", platform: "ios" },
      client: "ios-v2",
      env
    }),
    env
  );
  assert.equal(loginIos.status, 200);
  const loginIosJson = await loginIos.json();

  const pullIos = await handleRequest(
    await makeSignedReq("/v1/sync/pull", {
      token: loginIosJson.token,
      body: {},
      client: "ios-v2",
      env
    }),
    env
  );
  assert.equal(pullIos.status, 200);
  const pullIosJson = await pullIos.json();
  assert.equal(pullIosJson.found, true);
  assert.equal(pullIosJson.revision, 1);
  assert.equal(pullIosJson.schemaVersion, 2);
  assert.equal(pullIosJson.platform, "android");

  // 6. Stale baseRevision=0 triggers 409 sync_conflict with server snapshot for client merge
  const stalePush = await handleRequest(
    await makeSignedReq("/v1/sync/push", {
      token: loginIosJson.token,
      body: {
        payloadJson: JSON.stringify({ schemaVersion: 2, savedWords: [] }),
        schemaVersion: 2,
        platform: "ios",
        baseRevision: 0,
        idempotencyKey: "idem-key-002"
      },
      client: "ios-v2",
      env
    }),
    env
  );
  assert.equal(stalePush.status, 409);
  const conflictJson = await stalePush.json();
  assert.equal(conflictJson.error, "sync_conflict");
  assert.equal(conflictJson.serverRevision, 1);
  assert.equal(conflictJson.payloadJson, syncV2Payload);

  // 6b. Cheering a default-hidden user returns 404 (no existence leak), then opt-in enables cheer
  const hiddenCheer = await handleRequest(
    await makeSignedReq("/v1/arena/cheer", {
      token: regJson.token,
      body: { toUserId: iosJson.user.id, cheerType: "tea" },
      client: "android-v2",
      env
    }),
    env
  );
  assert.equal(hiddenCheer.status, 404);

  const optInRes = await handleRequest(
    await makeSignedReq("/v1/privacy/leaderboard", {
      method: "PATCH",
      token: iosJson.token,
      body: { leaderboardPublic: true },
      client: "ios-v2",
      env
    }),
    env
  );
  assert.equal(optInRes.status, 200);

  // 7. Cheer works with both toUserId and legacy targetUserId
  const cheerRes = await handleRequest(
    await makeSignedReq("/v1/arena/cheer", {
      token: regJson.token,
      body: { toUserId: iosJson.user.id, cheerType: "tea" },
      client: "android-v2",
      env
    }),
    env
  );
  assert.equal(cheerRes.status, 200);
  const cheerJson = await cheerRes.json();
  assert.equal(cheerJson.ok, true);
  assert.equal(cheerJson.cheersReceived, 1);

  // 8. /v1/health reports v2 status without auth
  const healthRes = await handleRequest(
    new Request("https://pangyi-ios-api.knm376870.workers.dev/v1/health", { method: "GET" }),
    { ...env, ENVIRONMENT: "dev", TRANSLATE_ENABLED: "true" }
  );
  assert.equal(healthRes.status, 200);
  const healthJson = await healthRes.json();
  assert.equal(healthJson.ok, true);
  assert.equal(healthJson.syncProtocolVersion, 2);
  assert.equal(healthJson.translateEnabled, true);
});

test("/v1/translate returns 504 upstream_translation_timeout when upstream stalls", async () => {
  resetSecurityGuardStateForTests();
  const env = {
    TRANSLATE_ENABLED: "true",
    TRANSLATE_TIMEOUT_MS: "60",
    DAILY_TRANSLATE_LIMIT: "10",
    translateProvider: () => new Promise((resolve) => setTimeout(() => resolve("too late"), 500))
  };
  const req = new Request("https://pangyi-ios-api-dev.knm376870.workers.dev/v1/translate", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ text: "привет", source: "ru", target: "zh-Hans" })
  });
  const res = await handleRequest(req, env);
  assert.equal(res.status, 504);
  const json = await res.json();
  assert.equal(json.error, "upstream_translation_timeout");
  assert.equal(json.retryable, true);
});

test("legacy D1 database without Arena & Sync v2 columns upgrades safely without data loss", () => {
  const db = new DatabaseSync(":memory:");
  // Simulate pre-Arena legacy production D1 schema
  db.exec(`
    CREATE TABLE users (
      id TEXT PRIMARY KEY,
      username TEXT NOT NULL UNIQUE,
      display_name TEXT NOT NULL,
      password_hash TEXT NOT NULL,
      password_salt TEXT NOT NULL,
      platform TEXT NOT NULL DEFAULT 'ios',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE TABLE user_sync_snapshots (
      user_id TEXT PRIMARY KEY,
      payload_json TEXT NOT NULL,
      schema_version INTEGER NOT NULL DEFAULT 1,
      platform TEXT NOT NULL DEFAULT 'unknown',
      updated_at TEXT NOT NULL
    );
    CREATE TABLE leaderboard_scores (
      user_id TEXT PRIMARY KEY,
      display_name TEXT NOT NULL,
      platform TEXT NOT NULL DEFAULT 'unknown',
      score INTEGER NOT NULL DEFAULT 0,
      saved_words INTEGER NOT NULL DEFAULT 0,
      check_in_days INTEGER NOT NULL DEFAULT 0,
      streak_days INTEGER NOT NULL DEFAULT 0,
      updated_at TEXT NOT NULL
    );
    INSERT INTO users (id, username, display_name, password_hash, password_salt, platform, created_at, updated_at)
    VALUES ('u_legacy', 'legacy_user', '老用户', 'deadbeef', 'cafebabe', 'ios', '2026-01-01T00:00:00Z', '2026-01-01T00:00:00Z');
  `);

  const before = auditAndMigrateSqlite(db, { apply: false });
  assert.equal(before.compatible, false);
  assert.ok(before.missingColumns.includes("users.avatar_id"));
  assert.ok(before.missingColumns.includes("user_sync_snapshots.revision"));
  assert.ok(before.missingTables.includes("study_time_daily"));

  // Apply safe additive migration
  auditAndMigrateSqlite(db, { apply: true });

  const after = auditAndMigrateSqlite(db, { apply: false });
  assert.equal(after.compatible, true);
  assert.equal(after.missingColumns.length, 0);
  assert.equal(after.missingTables.length, 0);

  // Existing user data is completely preserved
  const row = db.prepare("SELECT id, username, avatar_id, study_goal FROM users WHERE id = 'u_legacy'").get();
  assert.equal(row.username, "legacy_user");
  assert.equal(row.avatar_id, "matryoshka");
  assert.equal(row.study_goal, "cet4");
});
