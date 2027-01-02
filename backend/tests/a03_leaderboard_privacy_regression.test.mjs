import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";

if (!globalThis.crypto) globalThis.crypto = webcrypto;

import { handleRequest } from "../src/worker.mjs";
import { isUserPublicOnLeaderboard } from "../src/leaderboard_privacy.mjs";

function makeInMemoryArenaDB() {
  const users = new Map();
  const daily = new Map(); // `${userId}|${day}` -> row
  const cheers = new Set(); // `${from}|${to}|${day}`

  return {
    users,
    daily,
    cheers,
    prepare(sql) {
      let params = [];
      const stmt = {
        bind(...p) {
          params = p;
          return stmt;
        },
        async first() {
          if (sql.includes("SELECT leaderboard_public, is_anonymous_on_board, leaderboard_public_updated_at") && sql.includes("FROM users")) {
            return users.get(params[0]) || null;
          }
          if (sql.includes("SELECT id, cheers_received, leaderboard_public, is_anonymous_on_board FROM users")) {
            return users.get(params[0]) || null;
          }
          if (sql.includes("SELECT id FROM users WHERE id = ?1") || sql.includes("SELECT * FROM users WHERE id = ?1")) {
            return users.get(params[0]) || null;
          }
          if (sql.includes("SELECT id FROM users WHERE email = ?1")) {
            for (const u of users.values()) {
              if (u.email === params[0]) return { id: u.id };
            }
            return null;
          }
          if (sql.includes("SUM(focus_seconds)")) {
            const uid = params[0];
            let total = 0;
            let today = 0;
            let streak = 0;
            const todayKey = new Date().toISOString().slice(0, 10);
            for (const d of daily.values()) {
              if (d.user_id !== uid) continue;
              total += d.focus_seconds;
              if (d.day_utc === todayKey) today += d.focus_seconds;
              if (d.focus_seconds > 0) streak += 1;
            }
            return { total_seconds: total, today_seconds: today, active_days: streak };
          }
          return null;
        },
        async all() {
          if (sql.includes("FROM users u") && sql.includes("COALESCE(u.leaderboard_public, 0) = 1")) {
            // Return only public users with their aggregated focus_seconds
            const results = [];
            for (const u of users.values()) {
              if (!isUserPublicOnLeaderboard(u)) continue;
              let focusSeconds = 0;
              let totalSeconds = 0;
              for (const d of daily.values()) {
                if (d.user_id !== u.id) continue;
                focusSeconds += d.focus_seconds;
                totalSeconds += d.focus_seconds;
              }
              results.push({
                user_id: u.id,
                display_name: u.display_name,
                avatar_id: u.avatar_id || "matryoshka",
                study_goal: u.study_goal || "general",
                motto_ru: u.motto_ru || "",
                leaderboard_public: u.leaderboard_public,
                is_anonymous_on_board: u.is_anonymous_on_board,
                current_activity: u.current_activity || null,
                last_active_at: u.last_active_at || null,
                cheers_received: u.cheers_received || 0,
                focus_seconds: focusSeconds,
                total_seconds: totalSeconds,
                today_seconds: focusSeconds,
                active_days: focusSeconds > 0 ? 1 : 0,
              });
            }
            return { results };
          }
          if (sql.includes("FROM study_cheers")) {
            const uid = params[0];
            const day = params[1];
            const results = [];
            for (const c of cheers) {
              const [from, to, d] = c.split("|");
              if (from === uid && d === day) results.push({ to_user_id: to });
            }
            return { results };
          }
          if (sql.includes("FROM study_daily")) {
            const uid = params[0];
            const results = [];
            for (const d of daily.values()) {
              if (d.user_id === uid) results.push({ day_utc: d.day_utc, focus_seconds: d.focus_seconds });
            }
            return { results };
          }
          return { results: [] };
        },
        async run() {
          if (sql.includes("INSERT INTO users")) {
            const [id, username, name, hash, salt, platform, email, emailLower, avatar, goal, motto, createdAt] = params;
            users.set(id, {
              id,
              username,
              email,
              email_lower: emailLower,
              password_hash: hash,
              password_salt: salt,
              platform,
              display_name: name,
              avatar_id: avatar || "matryoshka",
              study_goal: goal || "cet4",
              motto_ru: motto || "",
              is_anonymous_on_board: 1,
              leaderboard_public: 0,
              leaderboard_public_updated_at: null,
              current_activity: "general",
              last_active_at: createdAt,
              cheers_received: 0,
              created_at: createdAt,
              updated_at: createdAt,
            });
            return { meta: { changes: 1 } };
          }
          if (sql.includes("UPDATE users") && sql.includes("SET leaderboard_public = ?1")) {
            const [pub, anon, nowIso, uid] = params;
            const u = users.get(uid);
            if (u) {
              u.leaderboard_public = pub;
              u.is_anonymous_on_board = anon;
              u.leaderboard_public_updated_at = nowIso;
              u.updated_at = nowIso;
            }
            return { meta: { changes: u ? 1 : 0 } };
          }
          if (sql.includes("UPDATE users") && sql.includes("SET display_name = ?1")) {
            const [displayName, avatarId, studyGoal, mottoRu, anon, pub, privAt, nowIso, uid] = params;
            const u = users.get(uid);
            if (u) {
              u.display_name = displayName;
              u.avatar_id = avatarId;
              u.study_goal = studyGoal;
              u.motto_ru = mottoRu;
              u.is_anonymous_on_board = anon;
              u.leaderboard_public = pub;
              u.leaderboard_public_updated_at = privAt;
              u.updated_at = nowIso;
            }
            return { meta: { changes: u ? 1 : 0 } };
          }
          if (sql.includes("INSERT INTO study_cheers")) {
            const key = `${params[0]}|${params[1]}|${params[2]}`;
            if (cheers.has(key)) throw new Error("UNIQUE constraint failed");
            cheers.add(key);
            return { meta: { changes: 1 } };
          }
          if (sql.includes("UPDATE users SET cheers_received = cheers_received + 1")) {
            const u = users.get(params[0]);
            if (u) u.cheers_received = (u.cheers_received || 0) + 1;
            return { meta: { changes: 1 } };
          }
          return { meta: { changes: 0 } };
        },
      };
      return stmt;
    },
  };
}

async function reqJson(env, method, path, { token = null, body = null } = {}) {
  const headers = { "Content-Type": "application/json" };
  if (token) headers.Authorization = `Bearer ${token}`;
  const req = new Request(`https://api.example.com${path}`, {
    method,
    headers,
    body: body ? JSON.stringify(body) : undefined,
  });
  const res = await handleRequest(req, env);
  const json = await res.json();
  return { status: res.status, headers: res.headers, json };
}

test("A03-01..15: 3-account leaderboard privacy cross-assertions, legacy anti-bypass, and multi-device revocation guard", async () => {
  const db = makeInMemoryArenaDB();
  const env = {
    DB: db,
    AUTH_TOKEN_SECRET: "test-secret-a03-regression-only",
  };

  // Register 3 synthetic accounts: Alpha (will opt in), Beta (stays hidden with highest score), Gamma (opts in then revokes)
  const regA = await reqJson(env, "POST", "/v1/arena/register", {
    body: { username: "alpha_pub", email: "alpha@example.com", password: "Password123!", displayName: "AlphaPublic" },
  });
  assert.equal(regA.status, 201);
  // A03-01: New accounts default to hidden (leaderboardPublic=false, isAnonymousOnBoard=true)
  assert.equal(regA.json.user.leaderboardPublic, false);
  assert.equal(regA.json.user.isAnonymousOnBoard, true);

  const regB = await reqJson(env, "POST", "/v1/arena/register", {
    body: { username: "beta_hid", email: "beta@example.com", password: "Password123!", displayName: "BetaSecretTop" },
  });
  assert.equal(regB.status, 201);

  const regC = await reqJson(env, "POST", "/v1/arena/register", {
    body: { username: "gamma_rev", email: "gamma@example.com", password: "Password123!", displayName: "GammaRevoked" },
  });
  assert.equal(regC.status, 201);

  const tokenA = regA.json.token;
  const tokenB = regB.json.token;
  const tokenC = regC.json.token;
  const idA = regA.json.user.id;
  const idB = regB.json.user.id;
  const idC = regC.json.user.id;

  // A03-02: Seed a legacy upgraded user with leaderboard_public=null, is_anonymous_on_board=0 -> must remain hidden!
  db.users.set("legacy-user-1", {
    id: "legacy-user-1",
    email: "legacy@test.local",
    display_name: "LegacyUnconsented",
    avatar_id: "bear",
    study_goal: "general",
    motto_ru: "",
    leaderboard_public: null,
    is_anonymous_on_board: 0,
    leaderboard_public_updated_at: null,
    cheers_received: 0,
  });
  assert.equal(isUserPublicOnLeaderboard(db.users.get("legacy-user-1")), false);

  // Seed study durations: Beta (hidden) has 7200s, Gamma has 3600s, Alpha has 1800s, Legacy has 9000s
  const todayKey = new Date().toISOString().slice(0, 10);
  db.daily.set(`${idA}|${todayKey}`, { user_id: idA, day_utc: todayKey, focus_seconds: 1800 });
  db.daily.set(`${idB}|${todayKey}`, { user_id: idB, day_utc: todayKey, focus_seconds: 2700 });
  db.daily.set(`${idC}|${todayKey}`, { user_id: idC, day_utc: todayKey, focus_seconds: 2400 });
  db.daily.set(`legacy-user-1|${todayKey}`, { user_id: "legacy-user-1", day_utc: todayKey, focus_seconds: 9000 });

  // Alpha and Gamma explicitly opt in
  const optA = await reqJson(env, "PATCH", "/v1/privacy/leaderboard", {
    token: tokenA,
    body: { leaderboardPublic: true },
  });
  assert.equal(optA.status, 200);
  assert.equal(optA.json.leaderboardPublic, true);

  const optC = await reqJson(env, "PATCH", "/v1/privacy/leaderboard", {
    token: tokenC,
    body: { leaderboardPublic: true },
  });
  assert.equal(optC.status, 200);
  const gammaOptInAt = optC.json.updatedAt;

  // A03-12: Legacy profile update sending isAnonymousOnBoard: false WITHOUT leaderboardPublic: true MUST NOT publish Beta
  const legacyBypass = await reqJson(env, "PATCH", "/v1/arena/profile", {
    token: tokenB,
    body: { displayName: "BetaSecretTop", isAnonymousOnBoard: false },
  });
  assert.equal(legacyBypass.status, 200);
  assert.equal(legacyBypass.json.user.leaderboardPublic, false);
  assert.equal(legacyBypass.json.user.isAnonymousOnBoard, true);

  // A03-04, A03-05, A03-06, A03-08, A03-14: Check today/week/month/total/league scopes + headers
  for (const scope of ["today", "week", "month", "total", "league"]) {
    const lb = await reqJson(env, "GET", `/v1/arena/leaderboard?scope=${scope}&limit=10&offset=0`, { token: tokenA });
    assert.equal(lb.status, 200);
    assert.match(lb.headers.get("Cache-Control") || "", /no-store/);
    assert.equal(lb.headers.get("Vary"), "Authorization");
    const names = lb.json.entries.map((e) => e.displayName);
    assert.ok(names.includes("AlphaPublic"), `Alpha should be visible in ${scope}`);
    assert.ok(names.includes("GammaRevoked"), `Gamma should be visible before revoke in ${scope}`);
    assert.ok(!names.includes("BetaSecretTop"), `Hidden Beta must NEVER appear in ${scope}`);
    assert.ok(!names.includes("LegacyUnconsented"), `Legacy user must NEVER appear in ${scope}`);
    assert.equal(lb.json.totalLearners, 2, `Pagination totalLearners must count only public users in ${scope}`);
    // A03-08: nextTargetName for Alpha (1800s) must be Gamma (3600s), NEVER hidden Beta (7200s) or Legacy (9000s)
    assert.equal(lb.json.nextTargetName, "GammaRevoked");
  }

  // A03-09: Hidden Beta still sees own viewerStats, while myEntry is null
  const lbForBeta = await reqJson(env, "GET", "/v1/arena/leaderboard?scope=today", { token: tokenB });
  assert.equal(lbForBeta.status, 200);
  assert.equal(lbForBeta.json.viewerLeaderboardPublic, false);
  assert.equal(lbForBeta.json.myEntry, null);
  assert.ok(lbForBeta.json.viewerStats, "Hidden user must retain private viewerStats");
  assert.equal(lbForBeta.json.viewerStats.todaySeconds, 2700);

  // A03-07: Cheering hidden Beta MUST be rejected with 404 target_not_found
  const cheerHidden = await reqJson(env, "POST", "/v1/arena/cheer", {
    token: tokenA,
    body: { toUserId: idB, cheerType: "tea" },
  });
  assert.equal(cheerHidden.status, 404);
  assert.equal(cheerHidden.json.error, "target_not_found");

  // Cheering public Gamma succeeds
  const cheerPublic = await reqJson(env, "POST", "/v1/arena/cheer", {
    token: tokenA,
    body: { toUserId: idC, cheerType: "tea" },
  });
  assert.equal(cheerPublic.status, 200);

  // Gamma revokes opt-in on Device B (ensure timestamp > gammaOptInAt)
  await new Promise((r) => setTimeout(r, 15));
  const revokeC = await reqJson(env, "PATCH", "/v1/privacy/leaderboard", {
    token: tokenC,
    body: { leaderboardPublic: false },
  });
  assert.equal(revokeC.status, 200);
  assert.equal(revokeC.json.leaderboardPublic, false);

  // A03-13: Device A sends stale opt-in with old expectedUpdatedAt or older clientUpdatedAt -> MUST return 409 and keep hidden!
  const staleExpected = await reqJson(env, "PATCH", "/v1/privacy/leaderboard", {
    token: tokenC,
    body: { leaderboardPublic: true, expectedUpdatedAt: gammaOptInAt },
  });
  assert.equal(staleExpected.status, 409);
  assert.equal(staleExpected.json.error, "privacy_version_conflict");
  assert.equal(staleExpected.json.leaderboardPublic, false);

  const staleClientTs = await reqJson(env, "PATCH", "/v1/arena/profile", {
    token: tokenC,
    body: { leaderboardPublic: true, clientUpdatedAt: gammaOptInAt },
  });
  assert.equal(staleClientTs.status, 409);
  assert.equal(staleClientTs.json.leaderboardPublic, false);

  // A03-14 & A03-15: After Gamma revokes, logged-out/anonymous leaderboard request shows ONLY Alpha (totalLearners=1)
  const loggedOutLb = await reqJson(env, "GET", "/v1/arena/leaderboard?scope=today");
  assert.equal(loggedOutLb.status, 200);
  assert.equal(loggedOutLb.json.totalLearners, 1);
  assert.deepEqual(loggedOutLb.json.entries.map((e) => e.displayName), ["AlphaPublic"]);
});
