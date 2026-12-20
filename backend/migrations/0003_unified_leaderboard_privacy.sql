-- Migration 0003: Unified Leaderboard Privacy Opt-In (P0)
-- Safe additive migration for legacy D1 databases.
-- 1. Adds explicit `leaderboard_public` (DEFAULT 0 = hidden) and `leaderboard_public_updated_at`.
-- 2. All existing legacy users without explicit opt-in default to `leaderboard_public = 0` (hidden).
-- 3. Zero deletion or modification of any user learning records, scores, or sync snapshots.
-- Note: Apply via `node backend/scripts/apply_safe_d1_migration.mjs <dev|production>` which checks PRAGMA table_info first.

-- ALTER TABLE users ADD COLUMN leaderboard_public INTEGER NOT NULL DEFAULT 0;
-- ALTER TABLE users ADD COLUMN leaderboard_public_updated_at TEXT;
-- CREATE INDEX IF NOT EXISTS idx_users_leaderboard_public ON users(leaderboard_public, is_anonymous_on_board);
