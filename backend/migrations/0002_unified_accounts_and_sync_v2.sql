-- Migration 0002: Safe additive migration for legacy D1 databases
-- Upgrades pre-Arena `users` and v1 `user_sync_snapshots` without dropping or deleting any user data.
-- NOTE: SQLite does not support `ADD COLUMN IF NOT EXISTS` in older engines; run via
-- `node backend/scripts/check_db_compat.mjs` or apply only missing statements after inspecting PRAGMA table_info.

-- 1. Ensure Arena tables exist
CREATE TABLE IF NOT EXISTS study_time_daily (
    user_id TEXT NOT NULL,
    day_utc TEXT NOT NULL,
    focus_seconds INTEGER NOT NULL DEFAULT 0,
    sessions_count INTEGER NOT NULL DEFAULT 0,
    words_reviewed INTEGER NOT NULL DEFAULT 0,
    last_activity TEXT NOT NULL DEFAULT 'general',
    first_active_hour_utc INTEGER,
    last_active_hour_utc INTEGER,
    updated_at TEXT NOT NULL,
    PRIMARY KEY (user_id, day_utc),
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_study_time_daily_day_seconds
    ON study_time_daily(day_utc, focus_seconds DESC);

CREATE TABLE IF NOT EXISTS study_cheers (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    from_user_id TEXT NOT NULL,
    to_user_id TEXT NOT NULL,
    day_utc TEXT NOT NULL,
    cheer_type TEXT NOT NULL DEFAULT 'tea',
    created_at TEXT NOT NULL,
    UNIQUE(from_user_id, to_user_id, day_utc),
    FOREIGN KEY (from_user_id) REFERENCES users(id) ON DELETE CASCADE,
    FOREIGN KEY (to_user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_study_cheers_to_day
    ON study_cheers(to_user_id, day_utc);

-- 2. Sync v2 metadata columns on user_sync_snapshots (apply if missing):
-- ALTER TABLE user_sync_snapshots ADD COLUMN revision INTEGER NOT NULL DEFAULT 1;
-- ALTER TABLE user_sync_snapshots ADD COLUMN idempotency_key TEXT;
-- ALTER TABLE user_sync_snapshots ADD COLUMN device_id TEXT;
-- ALTER TABLE user_sync_snapshots ADD COLUMN client_updated_at TEXT;

-- 3. Arena profile columns on legacy `users` (apply if missing):
-- ALTER TABLE users ADD COLUMN email TEXT;
-- ALTER TABLE users ADD COLUMN email_lower TEXT;
-- ALTER TABLE users ADD COLUMN avatar_id TEXT NOT NULL DEFAULT 'matryoshka';
-- ALTER TABLE users ADD COLUMN study_goal TEXT NOT NULL DEFAULT 'cet4';
-- ALTER TABLE users ADD COLUMN motto_ru TEXT NOT NULL DEFAULT 'Терпе́ние и труд всё перетру́т';
-- ALTER TABLE users ADD COLUMN is_anonymous_on_board INTEGER NOT NULL DEFAULT 0;
-- ALTER TABLE users ADD COLUMN current_activity TEXT NOT NULL DEFAULT 'idle';
-- ALTER TABLE users ADD COLUMN last_active_at TEXT;
-- ALTER TABLE users ADD COLUMN cheers_received INTEGER NOT NULL DEFAULT 0;
-- CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email_lower ON users(email_lower) WHERE email_lower IS NOT NULL;
-- CREATE INDEX IF NOT EXISTS idx_users_study_goal ON users(study_goal);
