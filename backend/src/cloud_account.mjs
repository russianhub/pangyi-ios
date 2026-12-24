import {
  NO_CACHE_PRIVACY_HEADERS,
  PUBLIC_LEADERBOARD_USER_SQL,
  isUserPublicOnLeaderboard,
  readUserLeaderboardPrivacy,
  invalidateLeaderboardPrivacyCache,
} from "./leaderboard_privacy.mjs";
/**
 * Cross-platform (iOS + Android) Auth, Leaderboard & Cloud Sync handlers
 * backed by Cloudflare D1 + Web Crypto PBKDF2-SHA256.
 *
 * Supports:
 * - Both opaque `sessions` tokens (`/v1/auth/*`) AND Arena HS256 JWT tokens (`/v1/arena/*`)
 * - Both 100k PBKDF2 and legacy 60k PBKDF2 password hashes
 * - Sync Protocol v2: optimistic concurrency (`baseRevision` -> 409 `sync_conflict`),
 *   idempotency (`idempotencyKey`), device tracking, and full v1 backward compatibility.
 */

import { verifyJwt, verifyPasswordFlexible, hashPassword as hashPasswordUnified } from "./auth_arena.mjs";

const USERNAME_RE = /^[a-z0-9_.-]{3,32}$/;
const SESSION_TTL_DAYS = 90;

function json(status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...NO_CACHE_PRIVACY_HEADERS
    }
  });
}

function bytesToHex(bytes) {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

function randomHex(byteLength) {
  const buf = new Uint8Array(byteLength);
  crypto.getRandomValues(buf);
  return bytesToHex(buf);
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

  // 1. Check opaque session table (`/v1/auth/*`)
  try {
    const row = await env.DB.prepare(
      `SELECT s.token, s.expires_at, u.id, u.username, u.display_name, u.platform, u.created_at
         FROM sessions s
         JOIN users u ON u.id = s.user_id
        WHERE s.token = ?1 AND s.expires_at > ?2
        LIMIT 1`
    ).bind(token, nowIso).first();
    if (row) {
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
  } catch {
    // Fall through to JWT verification
  }

  // 2. Check Arena HS256 JWT (`/v1/arena/*`) so Arena-logged-in users can call `/v1/sync/*` seamlessly
  const jwt = await verifyJwt(token, env);
  if (jwt?.sub) {
    const userRow = await env.DB.prepare(
      `SELECT id, username, display_name, platform, created_at
         FROM users WHERE id = ?1 LIMIT 1`
    ).bind(jwt.sub).first();
    if (userRow) {
      return {
        token,
        user: {
          id: userRow.id,
          username: userRow.username,
          displayName: userRow.display_name,
          platform: jwt.platform || userRow.platform || "unknown",
          createdAt: userRow.created_at
        }
      };
    }
  }

  return null;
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

async function readExistingSnapshot(db, userId) {
  try {
    const row = await db.prepare(
      `SELECT payload_json, schema_version, platform, updated_at, revision, idempotency_key, device_id, client_updated_at
         FROM user_sync_snapshots WHERE user_id = ?1 LIMIT 1`
    ).bind(userId).first();
    return { row, supportsV2Columns: true };
  } catch {
    const row = await db.prepare(
      `SELECT payload_json, schema_version, platform, updated_at
         FROM user_sync_snapshots WHERE user_id = ?1 LIMIT 1`
    ).bind(userId).first();
    return { row, supportsV2Columns: false };
  }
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
    const { saltHex: salt, hashHex: hash } = await hashPasswordUnified(password);
    const nowIso = new Date().toISOString();

    try {
      await env.DB.prepare(
        `INSERT INTO users (
           id, username, display_name, password_hash, password_salt, platform,
           is_anonymous_on_board, leaderboard_public, leaderboard_public_updated_at,
           created_at, updated_at
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, 1, 0, NULL, ?7, ?8)`
      ).bind(userId, username, displayName, hash, salt, platform, nowIso, nowIso).run();
    } catch {
      await env.DB.prepare(
        `INSERT INTO users (id, username, display_name, password_hash, password_salt, platform, created_at, updated_at)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)`
      ).bind(userId, username, displayName, hash, salt, platform, nowIso, nowIso).run();
    }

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
        leaderboardPublic: false,
        isAnonymousOnBoard: true,
        createdAt: nowIso
      }
    });
  }

  // 2. POST /v1/auth/login
  if (pathname === "/v1/auth/login") {
    const rawUser =
      typeof payload.username === "string" && payload.username.trim() ? payload.username :
      typeof payload.identifier === "string" && payload.identifier.trim() ? payload.identifier :
      typeof payload.account === "string" && payload.account.trim() ? payload.account : "";
    const username = rawUser.trim().toLowerCase();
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

    const valid = await verifyPasswordFlexible(password, user.password_salt, user.password_hash);
    if (!valid) {
      return json(401, { error: "invalid_credentials" });
    }

    const privacy = await readUserLeaderboardPrivacy(env.DB, user.id);
    const token = await issueSession(env, user.id, platform);
    return json(200, {
      token,
      user: {
        id: user.id,
        username: user.username,
        displayName: user.display_name,
        platform: platform === "unknown" ? user.platform : platform,
        leaderboardPublic: privacy.leaderboardPublic,
        isAnonymousOnBoard: !privacy.leaderboardPublic,
        createdAt: user.created_at
      }
    });
  }

  // 3. POST /v1/auth/me
  if (pathname === "/v1/auth/me") {
    const session = await resolveSessionUser(request, env);
    if (!session) return json(401, { error: "unauthorized" });
    const privacy = await readUserLeaderboardPrivacy(env.DB, session.user.id);
    return json(200, {
      user: {
        ...session.user,
        leaderboardPublic: privacy.leaderboardPublic,
        isAnonymousOnBoard: !privacy.leaderboardPublic
      }
    });
  }

  // 4. POST /v1/auth/logout
  if (pathname === "/v1/auth/logout") {
    const token = extractBearerToken(request);
    if (token) {
      await env.DB.prepare("DELETE FROM sessions WHERE token = ?1").bind(token).run();
    }
    return json(200, { ok: true });
  }

  // 4b. POST /v1/auth/delete (unified account deletion alias)
  if (pathname === "/v1/auth/delete") {
    const session = await resolveSessionUser(request, env);
    if (!session) return json(401, { error: "unauthorized" });
    const uid = session.user.id;
    for (const sql of [
      "DELETE FROM user_daily_usage WHERE user_id = ?1",
      "DELETE FROM entitlement_transactions WHERE user_id = ?1",
      "DELETE FROM redeem_redemptions WHERE user_id = ?1",
      "DELETE FROM user_entitlements WHERE user_id = ?1",
      "DELETE FROM study_cheers WHERE from_user_id = ?1 OR to_user_id = ?1",
      "DELETE FROM study_time_daily WHERE user_id = ?1",
      "DELETE FROM leaderboard_scores WHERE user_id = ?1",
      "DELETE FROM user_sync_snapshots WHERE user_id = ?1",
      "DELETE FROM sessions WHERE user_id = ?1",
    ]) {
      try { await env.DB.prepare(sql).bind(uid).run(); } catch { /* ignore */ }
    }
    await env.DB.prepare("DELETE FROM users WHERE id = ?1").bind(uid).run();
    invalidateLeaderboardPrivacyCache(uid);
    return json(200, { ok: true, deleted: true });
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

    // Always persist the user's personal score record (hiding never affects personal stats)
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

    const privacy = await readUserLeaderboardPrivacy(env.DB, session.user.id);
    let publicRank = null;
    if (privacy.leaderboardPublic) {
      try {
        const rankRow = await env.DB.prepare(
          `SELECT COUNT(*) AS ahead
             FROM leaderboard_scores ls
             INNER JOIN users u ON u.id = ls.user_id
            WHERE ${PUBLIC_LEADERBOARD_USER_SQL}
              AND (ls.score > ?1 OR (ls.score = ?1 AND ls.updated_at < ?2))`
        ).bind(score, nowIso).first();
        publicRank = (Number(rankRow?.ahead) || 0) + 1;
      } catch {
        publicRank = null;
      }
    }

    return json(200, {
      ok: true,
      leaderboardPublic: privacy.leaderboardPublic,
      rank: publicRank,
      score,
      savedWords,
      checkInDays,
      streakDays,
      updatedAt: nowIso
    });
  }

  // 6. POST /v1/leaderboard/top (P0 privacy fix: SQL-level opt-in filter + fail-closed)
  if (pathname === "/v1/leaderboard/top") {
    const session = await resolveSessionUser(request, env);
    const limit = Math.max(1, Math.min(100, Math.floor(Number(payload.limit) || 50)));
    const offset = Math.max(0, Math.floor(Number(payload.offset) || 0));

    let rows = [];
    let totalLearners = 0;
    let privacyDegraded = false;
    try {
      const countRow = await env.DB.prepare(
        `SELECT COUNT(*) AS cnt
           FROM leaderboard_scores ls
           INNER JOIN users u ON u.id = ls.user_id
          WHERE ${PUBLIC_LEADERBOARD_USER_SQL}`
      ).first();
      totalLearners = Number(countRow?.cnt) || 0;

      const queryRes = await env.DB.prepare(
        `SELECT ls.user_id, ls.display_name, ls.platform, ls.score, ls.saved_words,
                ls.check_in_days, ls.streak_days, ls.updated_at,
                u.leaderboard_public, u.is_anonymous_on_board
           FROM leaderboard_scores ls
           INNER JOIN users u ON u.id = ls.user_id
          WHERE ${PUBLIC_LEADERBOARD_USER_SQL}
          ORDER BY ls.score DESC, ls.updated_at ASC
          LIMIT ?1 OFFSET ?2`
      ).bind(limit, offset).all();
      rows = (queryRes?.results || []).filter((r) => isUserPublicOnLeaderboard(r));
    } catch {
      // Fail-closed: if privacy columns are missing or DB read fails, expose ZERO users
      rows = [];
      totalLearners = 0;
      privacyDegraded = true;
    }

    const activeProSet = new Set();
    try {
      const proRows = await env.DB.prepare(
        `SELECT user_id FROM user_entitlements
          WHERE tier = 'pro' AND status = 'active'
            AND (is_lifetime = 1 OR expires_at > ?1)`
      ).bind(new Date().toISOString()).all();
      for (const r of proRows?.results || []) {
        activeProSet.add(r.user_id);
      }
    } catch {
      // Ignore if user_entitlements table is absent in legacy fixtures
    }

    const entries = rows.map((row, idx) => ({
      rank: offset + idx + 1,
      userId: row.user_id,
      displayName: row.display_name,
      platform: row.platform,
      score: Number(row.score) || 0,
      savedWords: Number(row.saved_words) || 0,
      checkInDays: Number(row.check_in_days) || 0,
      streakDays: Number(row.streak_days) || 0,
      updatedAt: row.updated_at,
      isCurrentUser: Boolean(session && session.user.id === row.user_id),
      isPro: activeProSet.has(row.user_id)
    }));

    let myRank = null;
    let viewerLeaderboardPublic = false;
    let myStats = null;
    if (session) {
      const privacy = await readUserLeaderboardPrivacy(env.DB, session.user.id);
      viewerLeaderboardPublic = privacy.leaderboardPublic;
      if (privacy.degraded) privacyDegraded = true;

      const mine = await env.DB.prepare(
        `SELECT score, saved_words, check_in_days, streak_days, platform, display_name, updated_at
           FROM leaderboard_scores WHERE user_id = ?1 LIMIT 1`
      ).bind(session.user.id).first();
      if (mine) {
        myStats = {
          score: Number(mine.score) || 0,
          savedWords: Number(mine.saved_words) || 0,
          checkInDays: Number(mine.check_in_days) || 0,
          streakDays: Number(mine.streak_days) || 0,
          updatedAt: mine.updated_at
        };
        if (viewerLeaderboardPublic && !privacyDegraded) {
          try {
            const aheadRow = await env.DB.prepare(
              `SELECT COUNT(*) AS ahead
                 FROM leaderboard_scores ls
                 INNER JOIN users u ON u.id = ls.user_id
                WHERE ${PUBLIC_LEADERBOARD_USER_SQL}
                  AND (ls.score > ?1 OR (ls.score = ?1 AND ls.updated_at < ?2))`
            ).bind(mine.score, mine.updated_at).first();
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
              isCurrentUser: true,
              isPro: activeProSet.has(session.user.id)
            };
          } catch {
            myRank = null;
          }
        }
      }
    }

    return json(200, {
      entries,
      myRank,
      myStats,
      totalLearners,
      limit,
      offset,
      viewerLeaderboardPublic,
      privacyDegraded
    });
  }

  // 7. POST /v1/sync/push (v1 + v2 with idempotency & optimistic concurrency)
  if (pathname === "/v1/sync/push") {
    const session = await resolveSessionUser(request, env);
    if (!session) return json(401, { error: "unauthorized" });
    const snapshotJson = typeof payload.payloadJson === "string" ? payload.payloadJson : "";
    if (!snapshotJson || snapshotJson.length > 480_000) {
      return json(422, { error: "invalid_snapshot" });
    }
    // Validate JSON well-formedness to prevent corrupted snapshots from poisoning other devices
    try {
      const parsedSnap = JSON.parse(snapshotJson);
      if (!parsedSnap || typeof parsedSnap !== "object") {
        return json(422, { error: "invalid_snapshot_json" });
      }
    } catch {
      return json(422, { error: "invalid_snapshot_json" });
    }

    const schemaVersion = Math.max(1, Math.floor(Number(payload.schemaVersion) || 1));
    const platform = normalizePlatform(payload.platform || session.user.platform);
    const idempotencyKey = typeof payload.idempotencyKey === "string"
      ? payload.idempotencyKey.trim().slice(0, 128)
      : null;
    const deviceId = typeof payload.deviceId === "string"
      ? payload.deviceId.trim().slice(0, 64)
      : null;
    const clientUpdatedAt = typeof payload.clientUpdatedAt === "string"
      ? payload.clientUpdatedAt.trim().slice(0, 64)
      : null;
    const hasBaseRevision = Number.isInteger(payload.baseRevision) && payload.baseRevision >= 0;
    const baseRevision = hasBaseRevision ? payload.baseRevision : null;

    const { row: existing, supportsV2Columns } = await readExistingSnapshot(env.DB, session.user.id);
    const currentRevision = existing ? Math.max(1, Number(existing.revision || 1)) : 0;

    // 7a. Idempotency check: duplicate submission returns 200 without creating a new revision
    if (idempotencyKey && existing?.idempotency_key && existing.idempotency_key === idempotencyKey) {
      return json(200, {
        ok: true,
        deduplicated: true,
        revision: currentRevision,
        updatedAt: existing.updated_at,
        schemaVersion: Number(existing.schema_version) || schemaVersion
      });
    }

    // 7b. Optimistic concurrency check: if client's baseRevision is stale, return 409 + server snapshot
    if (baseRevision !== null && existing && currentRevision > baseRevision) {
      return json(409, {
        error: "sync_conflict",
        serverRevision: currentRevision,
        payloadJson: existing.payload_json,
        schemaVersion: Number(existing.schema_version) || 1,
        platform: existing.platform,
        updatedAt: existing.updated_at
      });
    }

    const nextRevision = currentRevision + 1;
    const nowIso = new Date().toISOString();

    if (supportsV2Columns) {
      try {
        await env.DB.prepare(
          `INSERT INTO user_sync_snapshots (user_id, payload_json, schema_version, platform, updated_at, revision, idempotency_key, device_id, client_updated_at)
           VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
           ON CONFLICT(user_id) DO UPDATE SET
             payload_json = excluded.payload_json,
             schema_version = excluded.schema_version,
             platform = excluded.platform,
             updated_at = excluded.updated_at,
             revision = excluded.revision,
             idempotency_key = excluded.idempotency_key,
             device_id = excluded.device_id,
             client_updated_at = excluded.client_updated_at`
        ).bind(
          session.user.id, snapshotJson, schemaVersion, platform, nowIso,
          nextRevision, idempotencyKey, deviceId, clientUpdatedAt || nowIso
        ).run();
      } catch {
        // Fallback for legacy D1 schemas before 0002 migration
        await env.DB.prepare(
          `INSERT INTO user_sync_snapshots (user_id, payload_json, schema_version, platform, updated_at)
           VALUES (?1, ?2, ?3, ?4, ?5)
           ON CONFLICT(user_id) DO UPDATE SET
             payload_json = excluded.payload_json,
             schema_version = excluded.schema_version,
             platform = excluded.platform,
             updated_at = excluded.updated_at`
        ).bind(session.user.id, snapshotJson, schemaVersion, platform, nowIso).run();
      }
    } else {
      await env.DB.prepare(
        `INSERT INTO user_sync_snapshots (user_id, payload_json, schema_version, platform, updated_at)
         VALUES (?1, ?2, ?3, ?4, ?5)
         ON CONFLICT(user_id) DO UPDATE SET
           payload_json = excluded.payload_json,
           schema_version = excluded.schema_version,
           platform = excluded.platform,
           updated_at = excluded.updated_at`
      ).bind(session.user.id, snapshotJson, schemaVersion, platform, nowIso).run();
    }

    return json(200, {
      ok: true,
      deduplicated: false,
      revision: nextRevision,
      updatedAt: nowIso,
      schemaVersion
    });
  }

  // 8. POST /v1/sync/pull
  if (pathname === "/v1/sync/pull") {
    const session = await resolveSessionUser(request, env);
    if (!session) return json(401, { error: "unauthorized" });
    const { row } = await readExistingSnapshot(env.DB, session.user.id);
    if (!row) {
      return json(200, { found: false, revision: 0 });
    }
    return json(200, {
      found: true,
      payloadJson: row.payload_json,
      schemaVersion: Number(row.schema_version) || 1,
      platform: row.platform,
      updatedAt: row.updated_at,
      revision: Math.max(1, Number(row.revision || 1)),
      deviceId: row.device_id || null
    });
  }

  return json(404, { error: "not_found" });
}
