const PBKDF2_ITERATIONS = 100_000;
const LEGACY_PBKDF2_ITERATIONS = 60_000;
const TOKEN_TTL_SECONDS = 30 * 24 * 3600; // 30 days
const MAX_HEARTBEAT_DELTA_SECONDS = 300; // anti-cheat per heartbeat
const MAX_DAILY_FOCUS_SECONDS = 16 * 3600; // 16h sanity ceiling per day
const LIVE_WINDOW_MS = 10 * 60 * 1000; // 10 minutes = "正在学"

const VALID_AVATARS = new Set([
  "matryoshka", "bear", "cosmonaut", "samovar", "balalaika", "husky",
  "cat", "bread", "train", "swan", "owl", "rocket"
]);

const VALID_GOALS = new Set(["cet4", "tem4", "trki", "abroad", "hobby"]);

const VALID_ACTIVITIES = new Set([
  "idle", "general", "lookup", "flashcard", "review",
  "listening", "reading", "speaking", "writing", "grammar", "exam"
]);

const VALID_CHEERS = new Set(["tea", "kvass", "molodets"]);

export const TRANS_SIBERIAN_STATIONS = [
  { id: "vladivostok", minMinutes: 0, nameZh: "符拉迪沃斯托克 · 启程站", nameRu: "Владивосток" },
  { id: "baikal", minMinutes: 60, nameZh: "贝加尔湖 · 冰封站", nameRu: "Байкал" },
  { id: "ural", minMinutes: 180, nameZh: "乌拉尔山 · 界碑站", nameRu: "Урал" },
  { id: "kazan", minMinutes: 420, nameZh: "喀山 · 伏尔加站", nameRu: "Казань" },
  { id: "spb", minMinutes: 900, nameZh: "圣彼得堡 · 涅瓦河站", nameRu: "Санкт-Петербург" },
  { id: "moscow", minMinutes: 1800, nameZh: "莫斯科 · 红场站", nameRu: "Москва" },
  { id: "baikonur", minMinutes: 3600, nameZh: "拜科努尔 · 宇航员", nameRu: "Байконур" }
];

export function computeStation(totalSeconds) {
  const totalMinutes = Math.max(0, Math.floor((totalSeconds || 0) / 60));
  let current = TRANS_SIBERIAN_STATIONS[0];
  let next = TRANS_SIBERIAN_STATIONS[1] || null;
  for (let i = 0; i < TRANS_SIBERIAN_STATIONS.length; i++) {
    if (totalMinutes >= TRANS_SIBERIAN_STATIONS[i].minMinutes) {
      current = TRANS_SIBERIAN_STATIONS[i];
      next = TRANS_SIBERIAN_STATIONS[i + 1] || null;
    }
  }
  return {
    id: current.id,
    nameZh: current.nameZh,
    nameRu: current.nameRu,
    minMinutes: current.minMinutes,
    nextStationId: next ? next.id : null,
    minutesToNext: next ? Math.max(0, next.minMinutes - totalMinutes) : 0
  };
}

function toHex(bytes) {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

function fromHex(hex) {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function base64UrlEncode(bytes) {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function base64UrlDecode(str) {
  const padded = str.replace(/-/g, "+").replace(/_/g, "/") + "=".repeat((4 - (str.length % 4)) % 4);
  const binary = atob(padded);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    out[i] = binary.charCodeAt(i);
  }
  return out;
}

function timingSafeEqual(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff === 0;
}

export async function hashPassword(password, saltHex, iterations = PBKDF2_ITERATIONS) {
  const enc = new TextEncoder();
  const saltBytes = saltHex ? fromHex(saltHex) : crypto.getRandomValues(new Uint8Array(16));
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    enc.encode(password),
    "PBKDF2",
    false,
    ["deriveBits"]
  );
  const bits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      salt: saltBytes,
      iterations,
      hash: "SHA-256"
    },
    keyMaterial,
    256
  );
  return {
    saltHex: toHex(saltBytes),
    hashHex: toHex(new Uint8Array(bits))
  };
}

/**
 * Verifies a password against both modern (100k PBKDF2) and legacy (60k PBKDF2) hashes
 * so accounts registered via either `/v1/arena/register` or `/v1/auth/register` interoperate.
 */
export async function verifyPasswordFlexible(password, saltHex, storedHashHex) {
  if (!saltHex || !storedHashHex || storedHashHex.length % 2 !== 0) return false;
  const storedBytes = fromHex(storedHashHex);
  const primary = await hashPassword(password, saltHex, PBKDF2_ITERATIONS);
  if (timingSafeEqual(fromHex(primary.hashHex), storedBytes)) {
    return true;
  }
  const legacy = await hashPassword(password, saltHex, LEGACY_PBKDF2_ITERATIONS);
  return timingSafeEqual(fromHex(legacy.hashHex), storedBytes);
}

function getAuthSecret(env) {
  return String(env?.AUTH_SECRET || "pangyi-dev-secret-change-in-prod");
}

function normalizePlatform(raw, fallback = "ios") {
  const v = typeof raw === "string" ? raw.trim().toLowerCase() : "";
  if (v === "ios" || v === "android" || v === "web") return v;
  return fallback;
}

export async function signJwt(payload, env) {
  const enc = new TextEncoder();
  const headerB64 = base64UrlEncode(enc.encode(JSON.stringify({ alg: "HS256", typ: "JWT" })));
  const nowSec = Math.floor(Date.now() / 1000);
  const fullPayload = { ...payload, iat: nowSec, exp: nowSec + TOKEN_TTL_SECONDS };
  const payloadB64 = base64UrlEncode(enc.encode(JSON.stringify(fullPayload)));
  const signingInput = `${headerB64}.${payloadB64}`;
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(getAuthSecret(env)),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(signingInput)));
  return `${signingInput}.${base64UrlEncode(sig)}`;
}

export async function verifyJwt(token, env) {
  if (typeof token !== "string") return null;
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  const [headerB64, payloadB64, sigB64] = parts;
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(getAuthSecret(env)),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const expectedSig = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, enc.encode(`${headerB64}.${payloadB64}`))
  );
  let actualSig;
  try {
    actualSig = base64UrlDecode(sigB64);
  } catch {
    return null;
  }
  if (!timingSafeEqual(expectedSig, actualSig)) return null;
  try {
    const payload = JSON.parse(new TextDecoder().decode(base64UrlDecode(payloadB64)));
    if (!payload?.sub || typeof payload.exp !== "number") return null;
    if (payload.exp < Math.floor(Date.now() / 1000)) return null;
    return payload;
  } catch {
    return null;
  }
}

async function authenticateRequest(request, env) {
  const auth = request.headers.get("authorization") || "";
  if (!auth.toLowerCase().startsWith("bearer ")) return null;
  const token = auth.slice(7).trim();
  if (!token) return null;
  const jwt = await verifyJwt(token, env);
  if (jwt) return jwt;

  // Fallback: accept opaque session tokens issued by `/v1/auth/*` for seamless dual-platform auth
  if (token.length >= 16 && env?.DB) {
    try {
      const nowIso = new Date().toISOString();
      const row = await env.DB.prepare(
        `SELECT s.user_id, u.username
           FROM sessions s
           JOIN users u ON u.id = s.user_id
          WHERE s.token = ?1 AND s.expires_at > ?2
          LIMIT 1`
      ).bind(token, nowIso).first();
      if (row?.user_id) {
        return { sub: row.user_id, username: row.username };
      }
    } catch {
      // Ignore if sessions table is absent in minimal test fixtures
    }
  }
  return null;
}

function dayUTCFromOffset(daysBack = 0) {
  const d = new Date(Date.now() - daysBack * 86400_000);
  return d.toISOString().slice(0, 10);
}

function formatUserRow(row) {
  return {
    id: row.id,
    username: row.username,
    email: row.email || null,
    displayName: row.display_name,
    platform: row.platform || "ios",
    avatarId: row.avatar_id || "matryoshka",
    studyGoal: row.study_goal || "cet4",
    mottoRu: row.motto_ru || "Терпе́ние и труд всё перетру́т",
    isAnonymousOnBoard: Boolean(row.is_anonymous_on_board),
    currentActivity: row.current_activity || "idle",
    cheersReceived: Number(row.cheers_received || 0),
    createdAt: row.created_at
  };
}

function computeBadges({ todaySeconds, firstActiveHourUtc, lastActiveHourUtc, cheersReceived }) {
  const badges = [];
  if (todaySeconds >= 3600) badges.push("declension_crusher");
  if (firstActiveHourUtc !== null && firstActiveHourUtc !== undefined) {
    const localHour = (Number(firstActiveHourUtc) + 8) % 24;
    if (localHour >= 4 && localHour < 7) badges.push("morning_owl");
  }
  if (lastActiveHourUtc !== null && lastActiveHourUtc !== undefined) {
    const localHour = (Number(lastActiveHourUtc) + 8) % 24;
    if (localHour >= 23 || localHour < 4) badges.push("night_owl");
  }
  if (Number(cheersReceived || 0) >= 5) badges.push("popular_buddy");
  return badges;
}

async function fetchUserStudyStats(db, userId) {
  const today = dayUTCFromOffset(0);
  const weekStart = dayUTCFromOffset(6);
  const row = await db.prepare(`
    SELECT
      COALESCE(SUM(CASE WHEN day_utc = ?2 THEN focus_seconds ELSE 0 END), 0) AS today_seconds,
      COALESCE(SUM(CASE WHEN day_utc >= ?3 THEN focus_seconds ELSE 0 END), 0) AS week_seconds,
      COALESCE(SUM(focus_seconds), 0) AS total_seconds,
      COUNT(DISTINCT CASE WHEN focus_seconds >= 60 THEN day_utc END) AS active_days
    FROM study_time_daily
    WHERE user_id = ?1
  `).bind(userId, today, weekStart).first();

  const todaySeconds = Number(row?.today_seconds || 0);
  const weekSeconds = Number(row?.week_seconds || 0);
  const totalSeconds = Number(row?.total_seconds || 0);
  const activeDays = Number(row?.active_days || 0);
  return {
    todaySeconds,
    weekSeconds,
    totalSeconds,
    activeDays,
    station: computeStation(totalSeconds)
  };
}

export async function handleAuthAndArenaRequest(request, env, url, readJSONBody, jsonResponse) {
  const path = url.pathname;
  if (!path.startsWith("/v1/arena/") && !path.startsWith("/v1/study/")) {
    return null;
  }

  if (!env?.DB) {
    return jsonResponse(503, { error: "database_unconfigured" });
  }

  const db = env.DB;

  // 1. POST /v1/arena/register
  if (path === "/v1/arena/register") {
    if (request.method !== "POST") return jsonResponse(405, { error: "method_not_allowed" });
    const parsed = await readJSONBody(request);
    if (parsed.error) return jsonResponse(parsed.error, { error: "invalid_request" });
    const body = parsed.body || {};

    const rawUsername = typeof body.username === "string" ? body.username.trim() : "";
    const rawEmail = typeof body.email === "string" ? body.email.trim() : "";
    const password = typeof body.password === "string" ? body.password : "";

    if (!/^[A-Za-z0-9_.\-]{3,24}$/.test(rawUsername)) {
      return jsonResponse(422, { error: "invalid_username" });
    }
    if (rawEmail && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(rawEmail)) {
      return jsonResponse(422, { error: "invalid_email" });
    }
    if (password.length < 6 || password.length > 72) {
      return jsonResponse(422, { error: "invalid_password" });
    }

    const usernameLower = rawUsername.toLowerCase();
    const emailLower = rawEmail ? rawEmail.toLowerCase() : null;

    const existing = await db.prepare(
      `SELECT id, LOWER(username) AS username_lower, email_lower FROM users WHERE LOWER(username) = ?1 OR (?2 IS NOT NULL AND email_lower = ?2) LIMIT 1`
    ).bind(usernameLower, emailLower).first();
    if (existing) {
      if (existing.username_lower === usernameLower) {
        return jsonResponse(409, { error: "username_taken" });
      }
      return jsonResponse(409, { error: "email_taken" });
    }

    const displayName = (typeof body.displayName === "string" && body.displayName.trim())
      ? body.displayName.trim().slice(0, 24)
      : rawUsername;
    const clientHeader = (request.headers.get("x-py-client") || "").toLowerCase();
    const inferredPlatform = clientHeader.includes("android") ? "android" : "ios";
    const platform = normalizePlatform(body.platform, inferredPlatform);
    const avatarId = VALID_AVATARS.has(body.avatarId) ? body.avatarId : "matryoshka";
    const studyGoal = VALID_GOALS.has(body.studyGoal) ? body.studyGoal : "cet4";
    const mottoRu = (typeof body.mottoRu === "string" && body.mottoRu.trim())
      ? body.mottoRu.trim().slice(0, 80)
      : "Терпе́ние и труд всё перетру́т";

    const userId = `u_${crypto.randomUUID().replace(/-/g, "").slice(0, 16)}`;
    const nowIso = new Date().toISOString();
    const { saltHex, hashHex } = await hashPassword(password);

    await db.prepare(`
      INSERT INTO users (
        id, username, display_name, password_hash, password_salt, platform,
        email, email_lower, avatar_id, study_goal, motto_ru,
        is_anonymous_on_board, current_activity, last_active_at, cheers_received,
        created_at, updated_at
      ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, 0, 'general', ?12, 0, ?12, ?12)
    `).bind(
      userId, rawUsername, displayName, hashHex, saltHex, platform,
      rawEmail || null, emailLower, avatarId, studyGoal, mottoRu, nowIso
    ).run();

    // Also seed leaderboard_scores row for cross-platform score board parity
    try {
      await db.prepare(`
        INSERT OR IGNORE INTO leaderboard_scores (user_id, display_name, platform, score, saved_words, check_in_days, streak_days, updated_at)
        VALUES (?1, ?2, ?3, 0, 0, 0, 0, ?4)
      `).bind(userId, displayName, platform, nowIso).run();
    } catch {
      // Ignore if leaderboard_scores table is absent in minimal fixtures
    }

    // Optional guest-to-account migration of today's locally accrued study seconds
    const guestSeconds = Math.min(
      MAX_DAILY_FOCUS_SECONDS,
      Math.max(0, Math.floor(Number(body.guestFocusSeconds || 0)))
    );
    if (guestSeconds > 0) {
      const today = dayUTCFromOffset(0);
      const hourUtc = new Date().getUTCHours();
      await db.prepare(`
        INSERT INTO study_time_daily (
          user_id, day_utc, focus_seconds, sessions_count, words_reviewed,
          last_activity, first_active_hour_utc, last_active_hour_utc, updated_at
        ) VALUES (?1, ?2, ?3, 1, 0, 'general', ?4, ?4, ?5)
      `).bind(userId, today, guestSeconds, hourUtc, nowIso).run();
    }

    const token = await signJwt({ sub: userId, username: rawUsername, platform }, env);
    const createdRow = await db.prepare(`SELECT * FROM users WHERE id = ?1`).bind(userId).first();
    const stats = await fetchUserStudyStats(db, userId);

    return jsonResponse(201, {
      token,
      user: formatUserRow(createdRow),
      stats
    });
  }

  // 2. POST /v1/arena/login
  if (path === "/v1/arena/login") {
    if (request.method !== "POST") return jsonResponse(405, { error: "method_not_allowed" });
    const parsed = await readJSONBody(request);
    if (parsed.error) return jsonResponse(parsed.error, { error: "invalid_request" });
    const body = parsed.body || {};

    const rawIdentifier =
      typeof body.identifier === "string" && body.identifier.trim() ? body.identifier :
      typeof body.account === "string" && body.account.trim() ? body.account :
      typeof body.username === "string" && body.username.trim() ? body.username : "";
    const identifier = rawIdentifier.trim().toLowerCase();
    const password = typeof body.password === "string" ? body.password : "";
    if (!identifier || !password) {
      return jsonResponse(422, { error: "invalid_credentials_input" });
    }

    const row = await db.prepare(
      `SELECT * FROM users WHERE LOWER(username) = ?1 OR email_lower = ?1 LIMIT 1`
    ).bind(identifier).first();
    if (!row) {
      return jsonResponse(401, { error: "invalid_credentials" });
    }

    const passwordOk = await verifyPasswordFlexible(password, row.password_salt, row.password_hash);
    if (!passwordOk) {
      return jsonResponse(401, { error: "invalid_credentials" });
    }

    const platform = normalizePlatform(body.platform, row.platform || "ios");
    const token = await signJwt({ sub: row.id, username: row.username, platform }, env);
    const stats = await fetchUserStudyStats(db, row.id);
    return jsonResponse(200, {
      token,
      user: formatUserRow({ ...row, platform }),
      stats
    });
  }

  // 2b. POST /v1/arena/logout
  if (path === "/v1/arena/logout") {
    if (request.method !== "POST") return jsonResponse(405, { error: "method_not_allowed" });
    const auth = request.headers.get("authorization") || "";
    const token = auth.toLowerCase().startsWith("bearer ") ? auth.slice(7).trim() : "";
    if (token) {
      try {
        await db.prepare("DELETE FROM sessions WHERE token = ?1").bind(token).run();
      } catch {
        // Ignore if sessions table is absent
      }
    }
    return jsonResponse(200, { ok: true });
  }

  // 3. GET /v1/arena/me
  if (path === "/v1/arena/me") {
    if (request.method !== "GET") return jsonResponse(405, { error: "method_not_allowed" });
    const session = await authenticateRequest(request, env);
    if (!session) return jsonResponse(401, { error: "unauthorized" });

    const row = await db.prepare(`SELECT * FROM users WHERE id = ?1`).bind(session.sub).first();
    if (!row) return jsonResponse(401, { error: "unauthorized" });
    const stats = await fetchUserStudyStats(db, row.id);
    return jsonResponse(200, { user: formatUserRow(row), stats });
  }

  // 4. PATCH /v1/arena/profile
  if (path === "/v1/arena/profile") {
    if (request.method !== "PATCH" && request.method !== "POST") {
      return jsonResponse(405, { error: "method_not_allowed" });
    }
    const session = await authenticateRequest(request, env);
    if (!session) return jsonResponse(401, { error: "unauthorized" });

    const parsed = await readJSONBody(request);
    if (parsed.error) return jsonResponse(parsed.error, { error: "invalid_request" });
    const body = parsed.body || {};

    const existing = await db.prepare(`SELECT * FROM users WHERE id = ?1`).bind(session.sub).first();
    if (!existing) return jsonResponse(401, { error: "unauthorized" });

    const displayName = (typeof body.displayName === "string" && body.displayName.trim())
      ? body.displayName.trim().slice(0, 24)
      : existing.display_name;
    const avatarId = VALID_AVATARS.has(body.avatarId) ? body.avatarId : existing.avatar_id;
    const studyGoal = VALID_GOALS.has(body.studyGoal) ? body.studyGoal : existing.study_goal;
    const mottoRu = (typeof body.mottoRu === "string" && body.mottoRu.trim())
      ? body.mottoRu.trim().slice(0, 80)
      : existing.motto_ru;
    const isAnon = typeof body.isAnonymousOnBoard === "boolean"
      ? (body.isAnonymousOnBoard ? 1 : 0)
      : existing.is_anonymous_on_board;

    const nowIso = new Date().toISOString();
    await db.prepare(`
      UPDATE users
      SET display_name = ?1, avatar_id = ?2, study_goal = ?3, motto_ru = ?4,
          is_anonymous_on_board = ?5, updated_at = ?6
      WHERE id = ?7
    `).bind(displayName, avatarId, studyGoal, mottoRu, isAnon, nowIso, session.sub).run();

    const updated = await db.prepare(`SELECT * FROM users WHERE id = ?1`).bind(session.sub).first();
    const stats = await fetchUserStudyStats(db, session.sub);
    return jsonResponse(200, { user: formatUserRow(updated), stats });
  }

  // 5. POST /v1/study/heartbeat
  if (path === "/v1/study/heartbeat") {
    if (request.method !== "POST") return jsonResponse(405, { error: "method_not_allowed" });
    const session = await authenticateRequest(request, env);
    if (!session) return jsonResponse(401, { error: "unauthorized" });

    const parsed = await readJSONBody(request);
    if (parsed.error) return jsonResponse(parsed.error, { error: "invalid_request" });
    const body = parsed.body || {};

    const rawDelta = Math.floor(Number(body.deltaSeconds || 0));
    if (!Number.isFinite(rawDelta) || rawDelta <= 0) {
      return jsonResponse(422, { error: "invalid_delta_seconds" });
    }
    const deltaSeconds = Math.min(MAX_HEARTBEAT_DELTA_SECONDS, rawDelta);
    const wordsDelta = Math.min(200, Math.max(0, Math.floor(Number(body.wordsReviewedDelta || 0))));
    const activity = VALID_ACTIVITIES.has(body.activity) ? body.activity : "general";

    const today = dayUTCFromOffset(0);
    const nowIso = new Date().toISOString();
    const hourUtc = new Date().getUTCHours();

    await db.prepare(`
      INSERT INTO study_time_daily (
        user_id, day_utc, focus_seconds, sessions_count, words_reviewed,
        last_activity, first_active_hour_utc, last_active_hour_utc, updated_at
      ) VALUES (?1, ?2, ?3, 1, ?4, ?5, ?6, ?6, ?7)
      ON CONFLICT(user_id, day_utc) DO UPDATE SET
        focus_seconds = MIN(?8, focus_seconds + excluded.focus_seconds),
        sessions_count = sessions_count + 1,
        words_reviewed = words_reviewed + excluded.words_reviewed,
        last_activity = excluded.last_activity,
        last_active_hour_utc = excluded.last_active_hour_utc,
        updated_at = excluded.updated_at
    `).bind(
      session.sub, today, deltaSeconds, wordsDelta, activity, hourUtc, nowIso, MAX_DAILY_FOCUS_SECONDS
    ).run();

    await db.prepare(`
      UPDATE users SET current_activity = ?1, last_active_at = ?2, updated_at = ?2 WHERE id = ?3
    `).bind(activity, nowIso, session.sub).run();

    const stats = await fetchUserStudyStats(db, session.sub);
    return jsonResponse(200, {
      acceptedDeltaSeconds: deltaSeconds,
      activity,
      stats
    });
  }

  // 6. GET /v1/arena/leaderboard
  if (path === "/v1/arena/leaderboard") {
    if (request.method !== "GET") return jsonResponse(405, { error: "method_not_allowed" });
    const session = await authenticateRequest(request, env);
    const viewerId = session?.sub || null;

    const scopeParam = (url.searchParams.get("scope") || "today").toLowerCase();
    const scope = ["today", "week", "total", "league"].includes(scopeParam) ? scopeParam : "today";
    const goalParam = (url.searchParams.get("goal") || "all").toLowerCase();
    const goalFilter = VALID_GOALS.has(goalParam) ? goalParam : "all";

    const today = dayUTCFromOffset(0);
    const weekStart = dayUTCFromOffset(6);
    const nowMs = Date.now();

    const { results } = await db.prepare(`
      SELECT
        u.id AS user_id,
        u.username,
        u.display_name,
        u.platform,
        u.avatar_id,
        u.study_goal,
        u.motto_ru,
        u.is_anonymous_on_board,
        u.current_activity,
        u.last_active_at,
        u.cheers_received,
        COALESCE(SUM(CASE WHEN s.day_utc = ?1 THEN s.focus_seconds ELSE 0 END), 0) AS today_seconds,
        COALESCE(SUM(CASE WHEN s.day_utc >= ?2 THEN s.focus_seconds ELSE 0 END), 0) AS week_seconds,
        COALESCE(SUM(s.focus_seconds), 0) AS total_seconds,
        MAX(CASE WHEN s.day_utc = ?1 THEN s.first_active_hour_utc END) AS first_active_hour_utc,
        MAX(CASE WHEN s.day_utc = ?1 THEN s.last_active_hour_utc END) AS last_active_hour_utc
      FROM users u
      LEFT JOIN study_time_daily s ON s.user_id = u.id
      GROUP BY u.id
    `).bind(today, weekStart).all();

    let cheeredTodaySet = new Set();
    if (viewerId) {
      const cheerRows = await db.prepare(
        `SELECT to_user_id FROM study_cheers WHERE from_user_id = ?1 AND day_utc = ?2`
      ).bind(viewerId, today).all();
      for (const r of cheerRows.results || []) {
        cheeredTodaySet.add(r.to_user_id);
      }
    }

    const enriched = (results || []).map((r) => {
      const todaySeconds = Number(r.today_seconds || 0);
      const weekSeconds = Number(r.week_seconds || 0);
      const totalSeconds = Number(r.total_seconds || 0);
      const station = computeStation(totalSeconds);
      const lastActiveMs = r.last_active_at ? Date.parse(r.last_active_at) : 0;
      const isLiveNow = Number.isFinite(lastActiveMs) && (nowMs - lastActiveMs) <= LIVE_WINDOW_MS;
      const metricSeconds =
        scope === "today" ? todaySeconds :
        (scope === "week" || scope === "league") ? weekSeconds :
        totalSeconds;

      return {
        userId: r.user_id,
        displayName: r.display_name,
        platform: r.platform || "ios",
        avatarId: r.avatar_id || "matryoshka",
        studyGoal: r.study_goal || "cet4",
        mottoRu: r.motto_ru || "Терпе́ние и труд всё перетру́т",
        isAnonymousOnBoard: Boolean(r.is_anonymous_on_board),
        focusSeconds: metricSeconds,
        todaySeconds,
        weekSeconds,
        totalSeconds,
        station,
        currentActivity: isLiveNow ? (r.current_activity || "general") : "idle",
        isLiveNow,
        badges: computeBadges({
          todaySeconds,
          firstActiveHourUtc: r.first_active_hour_utc,
          lastActiveHourUtc: r.last_active_hour_utc,
          cheersReceived: r.cheers_received
        }),
        cheersReceived: Number(r.cheers_received || 0),
        cheeredByMeToday: cheeredTodaySet.has(r.user_id),
        isMe: viewerId !== null && r.user_id === viewerId
      };
    });

    // Determine viewer's station if league scope is active
    const viewerItem = viewerId ? enriched.find((e) => e.userId === viewerId) : null;
    const targetStationId = scope === "league" && viewerItem ? viewerItem.station.id : null;

    const filtered = enriched.filter((e) => {
      if (e.isAnonymousOnBoard && !e.isMe) return false;
      if (goalFilter !== "all" && e.studyGoal !== goalFilter) return false;
      if (targetStationId && e.station.id !== targetStationId) return false;
      return true;
    });

    filtered.sort((a, b) => {
      if (b.focusSeconds !== a.focusSeconds) return b.focusSeconds - a.focusSeconds;
      if (b.totalSeconds !== a.totalSeconds) return b.totalSeconds - a.totalSeconds;
      return a.displayName.localeCompare(b.displayName);
    });

    const ranked = filtered.map((e, idx) => ({ ...e, rank: idx + 1 }));
    const myEntry = ranked.find((e) => e.isMe) || null;
    let nextTargetGapSeconds = 0;
    let nextTargetName = null;
    if (myEntry && myEntry.rank > 1) {
      const ahead = ranked[myEntry.rank - 2];
      nextTargetGapSeconds = Math.max(60, ahead.focusSeconds - myEntry.focusSeconds + 60);
      nextTargetName = ahead.displayName;
    }

    return jsonResponse(200, {
      scope,
      goal: goalFilter,
      leagueStation: targetStationId,
      serverTime: new Date().toISOString(),
      totalLearners: ranked.length,
      myEntry,
      nextTargetGapSeconds,
      nextTargetName,
      entries: ranked.slice(0, 50)
    });
  }

  // 7. POST /v1/arena/cheer
  if (path === "/v1/arena/cheer") {
    if (request.method !== "POST") return jsonResponse(405, { error: "method_not_allowed" });
    const session = await authenticateRequest(request, env);
    if (!session) return jsonResponse(401, { error: "unauthorized" });

    const parsed = await readJSONBody(request);
    if (parsed.error) return jsonResponse(parsed.error, { error: "invalid_request" });
    const body = parsed.body || {};

    const rawTarget =
      typeof body.toUserId === "string" && body.toUserId.trim() ? body.toUserId :
      typeof body.targetUserId === "string" && body.targetUserId.trim() ? body.targetUserId : "";
    const toUserId = rawTarget.trim();
    const cheerType = VALID_CHEERS.has(body.cheerType) ? body.cheerType : "tea";
    if (!toUserId || toUserId === session.sub) {
      return jsonResponse(422, { error: "invalid_cheer_target" });
    }

    const target = await db.prepare(`SELECT id, cheers_received FROM users WHERE id = ?1`).bind(toUserId).first();
    if (!target) return jsonResponse(404, { error: "target_not_found" });

    const today = dayUTCFromOffset(0);
    const nowIso = new Date().toISOString();
    try {
      await db.prepare(`
        INSERT INTO study_cheers (from_user_id, to_user_id, day_utc, cheer_type, created_at)
        VALUES (?1, ?2, ?3, ?4, ?5)
      `).bind(session.sub, toUserId, today, cheerType, nowIso).run();
    } catch {
      return jsonResponse(409, { error: "already_cheered_today" });
    }

    await db.prepare(
      `UPDATE users SET cheers_received = cheers_received + 1 WHERE id = ?1`
    ).bind(toUserId).run();

    const updated = await db.prepare(`SELECT cheers_received FROM users WHERE id = ?1`).bind(toUserId).first();
    return jsonResponse(200, {
      ok: true,
      cheerType,
      cheersReceived: Number(updated?.cheers_received || 0)
    });
  }

  // DELETE /v1/arena/account (App Store Guideline 5.1.1(v) in-app account deletion)
  if (path === "/v1/arena/account") {
    if (request.method !== "DELETE") return jsonResponse(405, { error: "method_not_allowed" });
    const session = await requireSession(request, env);
    if (!session) return jsonResponse(401, { error: "unauthorized" });
    const uid = session.sub;
    await db.prepare(`DELETE FROM study_cheers WHERE from_user_id = ?1 OR to_user_id = ?1`).bind(uid).run();
    await db.prepare(`DELETE FROM study_daily_logs WHERE user_id = ?1`).bind(uid).run();
    await db.prepare(`DELETE FROM users WHERE id = ?1`).bind(uid).run();
    return jsonResponse(200, { ok: true, deleted: true });
  }

  return jsonResponse(404, { error: "not_found" });
}
