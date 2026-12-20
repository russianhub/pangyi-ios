import { webcrypto } from "node:crypto";
if (!globalThis.crypto) globalThis.crypto = webcrypto;
import test from "node:test";
import assert from "node:assert/strict";
import { handleCloudAccountRoute } from "../src/cloud_account.mjs";

function makeInMemoryD1() {
  const users = new Map();
  const sessions = new Map();
  const scores = new Map();
  const snapshots = new Map();

  return {
    prepare(sql) {
      const normalized = sql.replace(/\s+/g, " ").trim();
      return {
        async first() {
          if (normalized.startsWith("SELECT COUNT(*) AS cnt FROM leaderboard_scores")) {
            const cnt = [...scores.values()].filter((r) => {
              const u = users.get(r.user_id);
              return u && u.leaderboard_public === 1 && u.is_anonymous_on_board === 0;
            }).length;
            return { cnt };
          }
          return null;
        },
        bind(...args) {
          return {
            async first() {
              if (normalized.startsWith("SELECT leaderboard_public, is_anonymous_on_board")) {
                const u = users.get(args[0]);
                return u ? { leaderboard_public: u.leaderboard_public, is_anonymous_on_board: u.is_anonymous_on_board, leaderboard_public_updated_at: u.leaderboard_public_updated_at || null } : null;
              }
              if (normalized.startsWith("SELECT id FROM users WHERE username = ?1")) {
                const u = [...users.values()].find((x) => x.username === args[0]);
                return u ? { id: u.id } : null;
              }
              if (normalized.startsWith("SELECT id, username, display_name, password_hash")) {
                return [...users.values()].find((x) => x.username === args[0]) || null;
              }
              if (normalized.startsWith("SELECT s.token, s.expires_at, u.id")) {
                const s = sessions.get(args[0]);
                if (!s || s.expires_at <= args[1]) return null;
                const u = users.get(s.user_id);
                if (!u) return null;
                return {
                  token: s.token,
                  expires_at: s.expires_at,
                  id: u.id,
                  username: u.username,
                  display_name: u.display_name,
                  platform: u.platform,
                  created_at: u.created_at
                };
              }
              if (normalized.startsWith("SELECT COUNT(*) AS ahead FROM leaderboard_scores")) {
                const ahead = [...scores.values()].filter((r) => { const u = users.get(r.user_id); return u && u.leaderboard_public === 1 && u.is_anonymous_on_board === 0 && (r.score > args[0] || (r.score === args[0] && args[1] && r.updated_at < args[1])); }).length;
                return { ahead };
              }
              if (normalized.startsWith("SELECT score, saved_words, check_in_days")) {
                return scores.get(args[0]) || null;
              }
              if (normalized.startsWith("SELECT payload_json, schema_version")) {
                return snapshots.get(args[0]) || null;
              }
              return null;
            },
            async all() {
              if (normalized.startsWith("SELECT ls.user_id, ls.display_name, ls.platform, ls.score")) {
                const limit = Number(args[0]) || 50;
                const offset = Number(args[1]) || 0;
                const sorted = [...scores.values()]
                  .map((r) => {
                    const u = users.get(r.user_id);
                    return u ? { ...r, leaderboard_public: u.leaderboard_public, is_anonymous_on_board: u.is_anonymous_on_board } : null;
                  })
                  .filter((r) => r && r.leaderboard_public === 1 && r.is_anonymous_on_board === 0)
                  .sort((a, b) => b.score - a.score || a.updated_at.localeCompare(b.updated_at))
                  .slice(offset, offset + limit);
                return { results: sorted };
              }
              return { results: [] };
            },
            async run() {
              if (normalized.startsWith("INSERT INTO users")) {
                const [id, username, display_name, password_hash, password_salt, platform, created_at, updated_at] = args;
                users.set(id, { id, username, display_name, password_hash, password_salt, platform, is_anonymous_on_board: 1, leaderboard_public: 0, leaderboard_public_updated_at: null, created_at, updated_at });
              } else if (normalized.startsWith("INSERT OR IGNORE INTO leaderboard_scores")) {
                const [user_id, display_name, platform, updated_at] = args;
                if (!scores.has(user_id)) {
                  scores.set(user_id, { user_id, display_name, platform, score: 0, saved_words: 0, check_in_days: 0, streak_days: 0, updated_at });
                }
              } else if (normalized.startsWith("INSERT INTO sessions")) {
                const [token, user_id, platform, created_at, expires_at] = args;
                sessions.set(token, { token, user_id, platform, created_at, expires_at });
              } else if (normalized.startsWith("DELETE FROM sessions")) {
                sessions.delete(args[0]);
              } else if (normalized.startsWith("INSERT INTO leaderboard_scores")) {
                const [user_id, display_name, platform, score, saved_words, check_in_days, streak_days, updated_at] = args;
                scores.set(user_id, { user_id, display_name, platform, score, saved_words, check_in_days, streak_days, updated_at });
              } else if (normalized.startsWith("UPDATE users SET leaderboard_public = ?1")) {
                const u = users.get(args[3]);
                if (u) { u.leaderboard_public = args[0]; u.is_anonymous_on_board = args[1]; u.leaderboard_public_updated_at = args[2]; }
              } else if (normalized.startsWith("INSERT INTO user_sync_snapshots")) {
                const [user_id, payload_json, schema_version, platform, updated_at] = args;
                snapshots.set(user_id, { user_id, payload_json, schema_version, platform, updated_at });
              }
              return { success: true };
            }
          };
        }
      };
    }
  };
}

function makeReq(path, body, token) {
  const headers = { "content-type": "application/json" };
  if (token) headers["authorization"] = `Bearer ${token}`;
  return new Request(`https://pangyi-ios-api.knm376870.workers.dev${path}`, {
    method: "POST",
    headers,
    body: JSON.stringify(body)
  });
}

test("cross-platform iOS + Android register, login, shared leaderboard, and cloud sync", async () => {
  const env = { DB: makeInMemoryD1() };

  // 1. Register iOS user
  const regIos = await handleCloudAccountRoute(
    "/v1/auth/register",
    makeReq("/v1/auth/register", {}),
    { username: "masha_ios", password: "password123", displayName: "玛莎(iOS)", platform: "ios" },
    env
  );
  assert.equal(regIos.status, 200);
  const iosData = await regIos.json();
  assert.ok(iosData.token.length >= 32);
  assert.equal(iosData.user.platform, "ios");

  // 2. Register Android user
  const regAnd = await handleCloudAccountRoute(
    "/v1/auth/register",
    makeReq("/v1/auth/register", {}),
    { username: "ivan_android", password: "password456", displayName: "伊万(Android)", platform: "android" },
    env
  );
  assert.equal(regAnd.status, 200);
  const andData = await regAnd.json();
  assert.equal(andData.user.platform, "android");

  // 2b. Verify newly registered users are hidden by default on /v1/leaderboard/top
  const hiddenTop = await (await handleCloudAccountRoute(
    "/v1/leaderboard/top",
    makeReq("/v1/leaderboard/top", {}, iosData.token),
    { limit: 20 },
    env
  )).json();
  assert.equal(hiddenTop.entries.length, 0);
  assert.equal(hiddenTop.myRank, null);

  // Explicitly opt both accounts into public leaderboard
  await env.DB.prepare("UPDATE users SET leaderboard_public = ?1, is_anonymous_on_board = ?2, leaderboard_public_updated_at = ?3 WHERE id = ?4").bind(1, 0, new Date().toISOString(), iosData.user.id).run();
  await env.DB.prepare("UPDATE users SET leaderboard_public = ?1, is_anonymous_on_board = ?2, leaderboard_public_updated_at = ?3 WHERE id = ?4").bind(1, 0, new Date().toISOString(), andData.user.id).run();

  // 3. Submit scores from both platforms
  const subIos = await handleCloudAccountRoute(
    "/v1/leaderboard/submit",
    makeReq("/v1/leaderboard/submit", {}, iosData.token),
    { score: 1200, savedWords: 80, checkInDays: 14, streakDays: 7, platform: "ios" },
    env
  );
  assert.equal(subIos.status, 200);

  const subAnd = await handleCloudAccountRoute(
    "/v1/leaderboard/submit",
    makeReq("/v1/leaderboard/submit", {}, andData.token),
    { score: 1850, savedWords: 120, checkInDays: 21, streakDays: 10, platform: "android" },
    env
  );
  assert.equal(subAnd.status, 200);
  const subAndJson = await subAnd.json();
  assert.equal(subAndJson.rank, 1);

  // 4. Query shared leaderboard from iOS user -> sees Android #1 and iOS #2!
  const topRes = await handleCloudAccountRoute(
    "/v1/leaderboard/top",
    makeReq("/v1/leaderboard/top", {}, iosData.token),
    { limit: 20 },
    env
  );
  assert.equal(topRes.status, 200);
  const topJson = await topRes.json();
  assert.equal(topJson.entries.length, 2);
  assert.equal(topJson.entries[0].displayName, "伊万(Android)");
  assert.equal(topJson.entries[0].platform, "android");
  assert.equal(topJson.entries[1].displayName, "玛莎(iOS)");
  assert.equal(topJson.entries[1].isCurrentUser, true);
  assert.equal(topJson.myRank.rank, 2);

  // 5. Same account logs in on Android and pulls snapshot pushed from iOS
  const pushRes = await handleCloudAccountRoute(
    "/v1/sync/push",
    makeReq("/v1/sync/push", {}, iosData.token),
    { payloadJson: '{"savedVocab":["привет"]}', schemaVersion: 1, platform: "ios" },
    env
  );
  assert.equal(pushRes.status, 200);

  const loginOnAndroid = await handleCloudAccountRoute(
    "/v1/auth/login",
    makeReq("/v1/auth/login", {}),
    { username: "masha_ios", password: "password123", platform: "android" },
    env
  );
  assert.equal(loginOnAndroid.status, 200);
  const loginJson = await loginOnAndroid.json();

  const pullRes = await handleCloudAccountRoute(
    "/v1/sync/pull",
    makeReq("/v1/sync/pull", {}, loginJson.token),
    {},
    env
  );
  assert.equal(pullRes.status, 200);
  const pullJson = await pullRes.json();
  assert.equal(pullJson.found, true);
  assert.equal(pullJson.payloadJson, '{"savedVocab":["привет"]}');
});
