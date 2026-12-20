/**
 * Unified Leaderboard Privacy Policy (P0 Security & Privacy Enforcement)
 *
 * Single source of truth for leaderboard visibility across ALL endpoints:
 * - GET  /v1/arena/leaderboard (today / week / month / total / league)
 * - POST /v1/leaderboard/top
 * - POST /v1/leaderboard/submit
 * - POST /v1/arena/cheer
 * - GET/PATCH/POST /v1/privacy/leaderboard
 * - PATCH /v1/arena/profile
 *
 * Fail-closed rules:
 * 1. New accounts default to hidden (`leaderboard_public = 0`, `is_anonymous_on_board = 1`).
 * 2. Legacy accounts without explicit opt-in default to hidden (`leaderboard_public = 0`).
 * 3. Any null/missing/malformed privacy record or DB read error defaults to hidden (`false`).
 * 4. Disabling public visibility immediately hides the user from all leaderboards & rank counts
 *    without affecting personal study records, scores, favorites, or progress.
 */

export const NO_CACHE_PRIVACY_HEADERS = {
  "Cache-Control": "no-store, no-cache, must-revalidate, private",
  "Pragma": "no-cache",
  "Vary": "Authorization",
};

/**
 * Authoritative SQL WHERE clause fragment for filtering public leaderboard participants.
 * Requires the `users` table aliased as `u`.
 */
export const PUBLIC_LEADERBOARD_USER_SQL =
  "COALESCE(u.leaderboard_public, 0) = 1 AND COALESCE(u.is_anonymous_on_board, 1) = 0";

/**
 * Optional in-isolate response cache map (kept empty/bypassed by default; explicitly purged
 * on every privacy toggle or account deletion to guarantee zero stale leaderboard leakage).
 */
const leaderboardResponseCache = new Map();

export function invalidateLeaderboardPrivacyCache(userId = null) {
  leaderboardResponseCache.clear();
  return { cleared: true, userId };
}

export function getLeaderboardCacheSizeForTests() {
  return leaderboardResponseCache.size;
}

export function seedLeaderboardCacheForTests(key, value) {
  leaderboardResponseCache.set(key, value);
}

/**
 * Fail-closed check: returns true ONLY when the user row explicitly opted in
 * (`leaderboard_public === 1` AND `is_anonymous_on_board !== 1`).
 */
export function isUserPublicOnLeaderboard(userRow) {
  if (!userRow || typeof userRow !== "object") return false;
  const optedIn = Number(userRow.leaderboard_public);
  const legacyHidden = userRow.is_anonymous_on_board === undefined || userRow.is_anonymous_on_board === null
    ? 0
    : Number(userRow.is_anonymous_on_board);
  return optedIn === 1 && legacyHidden === 0;
}

/**
 * Safely reads a user's leaderboard visibility from D1.
 * Fail-closed: if the query throws or columns/rows are missing, returns `{ leaderboardPublic: false }`.
 */
export async function readUserLeaderboardPrivacy(db, userId) {
  if (!db || !userId) {
    return { leaderboardPublic: false, updatedAt: null, degraded: true };
  }
  try {
    const row = await db.prepare(
      `SELECT leaderboard_public, is_anonymous_on_board, leaderboard_public_updated_at
         FROM users
        WHERE id = ?1
        LIMIT 1`
    ).bind(userId).first();
    if (!row) {
      return { leaderboardPublic: false, updatedAt: null, degraded: false };
    }
    const isPublic = isUserPublicOnLeaderboard(row);
    return {
      leaderboardPublic: isPublic,
      updatedAt: row.leaderboard_public_updated_at || null,
      degraded: false,
    };
  } catch {
    // Fail-closed on schema mismatch or transient DB read failure
    return { leaderboardPublic: false, updatedAt: null, degraded: true };
  }
}

/**
 * Persists a user's explicit leaderboard visibility preference and purges any caches.
 */
export async function setUserLeaderboardPrivacy(db, userId, leaderboardPublic) {
  const isPublic = leaderboardPublic === true;
  const nowIso = new Date().toISOString();
  const publicFlag = isPublic ? 1 : 0;
  const legacyAnonFlag = isPublic ? 0 : 1;

  await db.prepare(
    `UPDATE users
        SET leaderboard_public = ?1,
            is_anonymous_on_board = ?2,
            leaderboard_public_updated_at = ?3,
            updated_at = ?3
      WHERE id = ?4`
  ).bind(publicFlag, legacyAnonFlag, nowIso, userId).run();

  invalidateLeaderboardPrivacyCache(userId);
  return {
    leaderboardPublic: isPublic,
    isAnonymousOnBoard: !isPublic,
    updatedAt: nowIso,
  };
}
