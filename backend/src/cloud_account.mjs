/**
 * Cross-platform (iOS + Android) Auth, Leaderboard & Cloud Sync handlers
 * backed by Cloudflare D1 + Web Crypto PBKDF2-SHA256.
 */

const USERNAME_RE = /^[a-z0-9_.-]{3,32}$/;
const SESSION_TTL_DAYS = 90;

function json(status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store"
    }
  });
}

function bytesToHex(bytes) {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

function hexToBytes(hex) {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function randomHex(byteLength) {
  const buf = new Uint8Array(byteLength);
  crypto.getRandomValues(buf);
  return bytesToHex(buf);
}

async function hashPassword(password, saltHex) {
  const enc = new TextEncoder();
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    enc.encode(password),
    "PBKDF2",
    false,
    ["deriveBits"]
  );
  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      salt: hexToBytes(saltHex),
      iterations: 60000,
      hash: "SHA-256"
    },
    keyMaterial,
    256
  );
  return bytesToHex(new Uint8Array(derivedBits));
}

function constantTimeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

function normalizePlatform(raw) {
  const v = typeof raw === "string" ? raw.trim().toLowerCase() : "";
  if (v === "ios" || v === "android" || v === "web") return v;
  return "unknown";
}

function extractBearerToken(request) {
  const header = request.headers.get("authorization") || "";
  if (!header.toLowerCase().startsWith("bearer ")) return "";
  return header.slice(7).trim();
}

async function resolveSessionUser(request, env) {
  const token = extractBearerToken(request);
  if (!token || token.length < 16 || !env.DB) return null;
  const nowIso = new Date().toISOString();
  const row = await env.DB.prepare(
    `SELECT s.token, s.expires_at, u.id, u.username, u.display_name, u.platform, u.created_at
       FROM sessions s
       JOIN users u ON u.id = s.user_id
      WHERE s.token = ?1 AND s.expires_at > ?2
      LIMIT 1`
  ).bind(token, nowIso).first();
  if (!row) return null;
  return {
    token: row.token,
    user: {
      id: row.id,
      username: row.username,
      displayName: row.display_name,
      platform: row.platform,
      createdAt: row.created_at
    }
  };
}

async function issueSession(env, userId, platform) {
  const token = randomHex(32);
  const now = new Date();
  const expires = new Date(now.getTime() + SESSION_TTL_DAYS * 86400 * 1000);
  await env.DB.prepare(
    `INSERT INTO sessions (token, user_id, platform, created_at, expires_at)
     VALUES (?1, ?2, ?3, ?4, ?5)`
  ).bind(token, userId, platform, now.toISOString(), expires.toISOString()).run();
  return token;
}

export function isCloudAccountRoute(pathname) {
  return pathname.startsWith("/v1/auth/") ||
    pathname.startsWith("/v1/leaderboard/") ||
    pathname.startsWith("/v1/sync/");
}

export async function handleCloudAccountRoute(pathname, request, payload, env) {
  if (!env.DB) {
    return json(503, { error: "database_unavailable" });
  }

  // 1. POST /v1/auth/register
  if (pathname === "/v1/auth/register") {
    const username = typeof payload.username === "string" ? payload.username.trim().toLowerCase() : "";
    const password = typeof payload.password === "string" ? payload.password : "";
    const displayNameRaw = typeof payload.displayName === "string" ? payload.displayName.trim() : "";
    const displayName = (displayNameRaw || username).slice(0, 32);
    const platform = normalizePlatform(payload.platform);

    if (!USERNAME_RE.test(username)) {
      return json(422, { error: "invalid_username" });
    }
    if (password.length < 6 || password.length > 128) {
      return json(422, { error: "invalid_password" });
    }

    const existing = await env.DB.prepare(
      "SELECT id FROM users WHERE username = ?1 LIMIT 1"
    ).bind(username).first();
    if (existing) {
      return json(409, { error: "username_taken" });
    }

    const userId = "usr_" + randomHex(12);
    const salt = randomHex(16);
    const hash = await hashPassword(password, salt);
    const nowIso = new Date().toISOString();

    await env.DB.prepare(
      `INSERT INTO users (id, username, display_name, password_hash, password_salt, platform, created_at, updated_at)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)`
    ).bind(userId, username, displayName, hash, salt, platform, nowIso, nowIso).run();

    await env.DB.prepare(
      `INSERT OR IGNORE INTO leaderboard_scores (user_id, display_name, platform, score, saved_words, check_in_days, streak_days, updated_at)
       VALUES (?1, ?2, ?3, 0, 0, 0, 0, ?4)`
    ).bind(userId, displayName, platform, nowIso).run();

    const token = await issueSession(env, userId, platform);
    return json(200, {
      token,
      user: {
        id: userId,
        username,
        displayName,
        platform,
        createdAt: nowIso
      }
    });
  }

  // 2. POST /v1/auth/login
  if (pathname === "/v1/auth/login") {
    const username = typeof payload.username === "string" ? payload.username.trim().toLowerCase() : "";
    const password = typeof payload.password === "string" ? payload.password : "";
    const platform = normalizePlatform(payload.platform);

    if (!USERNAME_RE.test(username) || password.length < 6) {
      return json(422, { error: "invalid_credentials_format" });
    }

    const user = await env.DB.prepare(
      `SELECT id, username, display_name, password_hash, password_salt, platform, created_at
         FROM users WHERE username = ?1 LIMIT 1`
    ).bind(username).first();

    if (!user) {
      return json(401, { error: "invalid_credentials" });
    }

    const candidateHash = await hashPassword(password, user.password_salt);
    if (!constantTimeEqual(candidateHash, user.password_hash)) {
      return json(401, { error: "invalid_credentials" });
    }

    const token = await issueSession(env, user.id, platform);
    return json(200, {
      token,
      user: {
        id: user.id,
        username: user.username,
        displayName: user.display_name,
        platform: platform === "unknown" ? user.platform : platform,
        createdAt: user.created_at
      }
    });
  }

  // 3. POST /v1/auth/me
  if (pathname === "/v1/auth/me") {
    const session = await resolveSessionUser(request, env);
    if (!session) return json(401, { error: "unauthorized" });
    return json(200, { user: session.user });
  }

  // 4. POST /v1/auth/logout
  if (pathname === "/v1/auth/logout") {
    const token = extractBearerToken(request);
    if (token) {
      await env.DB.prepare("DELETE FROM sessions WHERE token = ?1").bind(token).run();
    }
    return json(200, { ok: true });
  }

  // 5. POST /v1/leaderboard/submit
  if (pathname === "/v1/leaderboard/submit") {
    const session = await resolveSessionUser(request, env);
    if (!session) return json(401, { error: "unauthorized" });

    const score = Math.max(0, Math.min(10_000_000, Math.floor(Number(payload.score) || 0)));
    const savedWords = Math.max(0, Math.min(500_000, Math.floor(Number(payload.savedWords) || 0)));
    const checkInDays = Math.max(0, Math.min(10_000, Math.floor(Number(payload.checkInDays) || 0)));
    const streakDays = Math.max(0, Math.min(10_000, Math.floor(Number(payload.streakDays) || 0)));
    const platform = normalizePlatform(payload.platform || session.user.platform);
    const displayName = (typeof payload.displayName === "string" && payload.displayName.trim())
      ? payload.displayName.trim().slice(0, 32)
      : session.user.displayName;
    const nowIso = new Date().toISOString();

    await env.DB.prepare(
      `INSERT INTO leaderboard_scores (user_id, display_name, platform, score, saved_words, check_in_days, streak_days, updated_at)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
       ON CONFLICT(user_id) DO UPDATE SET
         display_name = excluded.display_name,
         platform = excluded.platform,
         score = excluded.score,
         saved_words = excluded.saved_words,
         check_in_days = excluded.check_in_days,
         streak_days = excluded.streak_days,
         updated_at = excluded.updated_at`
    ).bind(session.user.id, displayName, platform, score, savedWords, checkInDays, streakDays, nowIso).run();

    const rankRow = await env.DB.prepare(
      `SELECT COUNT(*) AS ahead FROM leaderboard_scores WHERE score > ?1`
    ).bind(score).first();

    return json(200, {
      ok: true,
      rank: (Number(rankRow?.ahead) || 0) + 1,
      score,
      savedWords,
      checkInDays,
      streakDays,
      updatedAt: nowIso
    });
  }

  // 6. POST /v1/leaderboard/top
  if (pathname === "/v1/leaderboard/top") {
    const session = await resolveSessionUser(request, env);
    const limit = Math.max(1, Math.min(100, Math.floor(Number(payload.limit) || 50)));

    const rows = await env.DB.prepare(
      `SELECT user_id, display_name, platform, score, saved_words, check_in_days, streak_days, updated_at
         FROM leaderboard_scores
        ORDER BY score DESC, updated_at ASC
        LIMIT ?1`
    ).bind(limit).all();

    const entries = (rows?.results || []).map((row, idx) => ({
      rank: idx + 1,
      userId: row.user_id,
      displayName: row.display_name,
      platform: row.platform,
      score: Number(row.score) || 0,
      savedWords: Number(row.saved_words) || 0,
      checkInDays: Number(row.check_in_days) || 0,
      streakDays: Number(row.streak_days) || 0,
      updatedAt: row.updated_at,
      isCurrentUser: Boolean(session && session.user.id === row.user_id)
    }));

    let myRank = null;
    if (session) {
      const mine = await env.DB.prepare(
        `SELECT score, saved_words, check_in_days, streak_days, platform, display_name, updated_at
           FROM leaderboard_scores WHERE user_id = ?1 LIMIT 1`
      ).bind(session.user.id).first();
      if (mine) {
        const aheadRow = await env.DB.prepare(
          `SELECT COUNT(*) AS ahead FROM leaderboard_scores WHERE score > ?1`
        ).bind(mine.score).first();
        myRank = {
          rank: (Number(aheadRow?.ahead) || 0) + 1,
          userId: session.user.id,
          displayName: mine.display_name,
          platform: mine.platform,
          score: Number(mine.score) || 0,
          savedWords: Number(mine.saved_words) || 0,
          checkInDays: Number(mine.check_in_days) || 0,
          streakDays: Number(mine.streak_days) || 0,
          updatedAt: mine.updated_at,
          isCurrentUser: true
        };
      }
    }

    return json(200, {
      entries,
      myRank
    });
  }

  // 7. POST /v1/sync/push
  if (pathname === "/v1/sync/push") {
    const session = await resolveSessionUser(request, env);
    if (!session) return json(401, { error: "unauthorized" });
    const snapshotJson = typeof payload.payloadJson === "string" ? payload.payloadJson : "";
    if (!snapshotJson || snapshotJson.length > 480_000) {
      return json(422, { error: "invalid_snapshot" });
    }
    const schemaVersion = Math.max(1, Math.floor(Number(payload.schemaVersion) || 1));
    const platform = normalizePlatform(payload.platform || session.user.platform);
    const nowIso = new Date().toISOString();

    await env.DB.prepare(
      `INSERT INTO user_sync_snapshots (user_id, payload_json, schema_version, platform, updated_at)
       VALUES (?1, ?2, ?3, ?4, ?5)
       ON CONFLICT(user_id) DO UPDATE SET
         payload_json = excluded.payload_json,
         schema_version = excluded.schema_version,
         platform = excluded.platform,
         updated_at = excluded.updated_at`
    ).bind(session.user.id, snapshotJson, schemaVersion, platform, nowIso).run();

    return json(200, { ok: true, updatedAt: nowIso, schemaVersion });
  }

  // 8. POST /v1/sync/pull
  if (pathname === "/v1/sync/pull") {
    const session = await resolveSessionUser(request, env);
    if (!session) return json(401, { error: "unauthorized" });
    const row = await env.DB.prepare(
      `SELECT payload_json, schema_version, platform, updated_at
         FROM user_sync_snapshots WHERE user_id = ?1 LIMIT 1`
    ).bind(session.user.id).first();
    if (!row) {
      return json(200, { found: false });
    }
    return json(200, {
      found: true,
      payloadJson: row.payload_json,
      schemaVersion: Number(row.schema_version) || 1,
      platform: row.platform,
      updatedAt: row.updated_at
    });
  }

  return json(404, { error: "not_found" });
}
