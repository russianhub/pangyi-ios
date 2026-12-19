CREATE TABLE IF NOT EXISTS lexemes (
    id TEXT PRIMARY KEY,
    lemma TEXT NOT NULL,
    stressed_lemma TEXT NOT NULL,
    pos TEXT NOT NULL,
    gender TEXT,
    aspect TEXT,
    gloss_zh TEXT NOT NULL,
    examples_json TEXT NOT NULL DEFAULT '[]',
    revision_url TEXT NOT NULL,
    license_url TEXT NOT NULL DEFAULT 'https://creativecommons.org/licenses/by-sa/4.0/',
    frequency_rank INTEGER NOT NULL DEFAULT 1000
);

CREATE TABLE IF NOT EXISTS word_forms (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    lexeme_id TEXT NOT NULL,
    surface TEXT NOT NULL,
    folded_surface TEXT NOT NULL,
    stressed_surface TEXT NOT NULL,
    form_label_zh TEXT NOT NULL,
    gram_tags_json TEXT NOT NULL DEFAULT '[]',
    FOREIGN KEY (lexeme_id) REFERENCES lexemes(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_word_forms_folded ON word_forms(folded_surface);
CREATE INDEX IF NOT EXISTS idx_word_forms_lexeme ON word_forms(lexeme_id);

CREATE TABLE IF NOT EXISTS daily_usage (
    day_utc TEXT NOT NULL,
    endpoint TEXT NOT NULL,
    count INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (day_utc, endpoint)
);

-- === Auth & Trans-Siberian Study Arena ===
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    username TEXT NOT NULL UNIQUE,
    username_lower TEXT NOT NULL UNIQUE,
    email TEXT UNIQUE,
    email_lower TEXT UNIQUE,
    password_hash TEXT NOT NULL,
    password_salt TEXT NOT NULL,
    display_name TEXT NOT NULL,
    avatar_id TEXT NOT NULL DEFAULT 'matryoshka',
    study_goal TEXT NOT NULL DEFAULT 'cet4',
    motto_ru TEXT NOT NULL DEFAULT 'Терпе́ние и труд всё перетру́т',
    is_anonymous_on_board INTEGER NOT NULL DEFAULT 0,
    current_activity TEXT NOT NULL DEFAULT 'idle',
    last_active_at TEXT,
    cheers_received INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_users_username_lower ON users(username_lower);
CREATE INDEX IF NOT EXISTS idx_users_email_lower ON users(email_lower);
CREATE INDEX IF NOT EXISTS idx_users_study_goal ON users(study_goal);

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
