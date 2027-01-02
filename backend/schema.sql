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

-- Cross-platform (iOS + Android) Account, Leaderboard, Cloud Sync & Trans-Siberian Study Arena
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    username TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    password_hash TEXT NOT NULL,
    password_salt TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'ios',
    email TEXT UNIQUE,
    email_lower TEXT UNIQUE,
    avatar_id TEXT NOT NULL DEFAULT 'matryoshka',
    study_goal TEXT NOT NULL DEFAULT 'cet4',
    motto_ru TEXT NOT NULL DEFAULT 'Терпе́ние и труд всё перетру́т',
    is_anonymous_on_board INTEGER NOT NULL DEFAULT 1,
    leaderboard_public INTEGER NOT NULL DEFAULT 0,
    leaderboard_public_updated_at TEXT,
    current_activity TEXT NOT NULL DEFAULT 'idle',
    last_active_at TEXT,
    cheers_received INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_users_username ON users(username);
CREATE INDEX IF NOT EXISTS idx_users_email_lower ON users(email_lower);
CREATE INDEX IF NOT EXISTS idx_users_study_goal ON users(study_goal);
CREATE INDEX IF NOT EXISTS idx_users_leaderboard_public ON users(leaderboard_public, is_anonymous_on_board);

CREATE TABLE IF NOT EXISTS sessions (
    token TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'unknown',
    created_at TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);

CREATE TABLE IF NOT EXISTS leaderboard_scores (
    user_id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'unknown',
    score INTEGER NOT NULL DEFAULT 0,
    saved_words INTEGER NOT NULL DEFAULT 0,
    check_in_days INTEGER NOT NULL DEFAULT 0,
    streak_days INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_leaderboard_score ON leaderboard_scores(score DESC, updated_at ASC);

CREATE TABLE IF NOT EXISTS user_sync_snapshots (
    user_id TEXT PRIMARY KEY,
    payload_json TEXT NOT NULL,
    schema_version INTEGER NOT NULL DEFAULT 2,
    platform TEXT NOT NULL DEFAULT 'unknown',
    updated_at TEXT NOT NULL,
    revision INTEGER NOT NULL DEFAULT 1,
    idempotency_key TEXT,
    device_id TEXT,
    client_updated_at TEXT,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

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

-- Cross-platform Commercialization: Entitlements, Redeem Codes, StoreKit 2 Transactions & Tiered Quotas
CREATE TABLE IF NOT EXISTS user_entitlements (
    user_id TEXT PRIMARY KEY,
    tier TEXT NOT NULL DEFAULT 'free',
    plan_id TEXT NOT NULL DEFAULT 'free',
    source TEXT NOT NULL DEFAULT 'free',
    status TEXT NOT NULL DEFAULT 'inactive',
    is_lifetime INTEGER NOT NULL DEFAULT 0,
    expires_at TEXT,
    original_transaction_id TEXT,
    latest_transaction_id TEXT,
    updated_at TEXT NOT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_user_entitlements_tier_expires
    ON user_entitlements(tier, expires_at);

CREATE TABLE IF NOT EXISTS redeem_codes (
    code_hash TEXT PRIMARY KEY,
    code_prefix TEXT NOT NULL,
    plan_id TEXT NOT NULL,
    duration_days INTEGER NOT NULL DEFAULT 30,
    is_lifetime INTEGER NOT NULL DEFAULT 0,
    batch_name TEXT NOT NULL DEFAULT 'default',
    max_uses INTEGER NOT NULL DEFAULT 1,
    used_count INTEGER NOT NULL DEFAULT 0,
    expires_at TEXT,
    revoked INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_redeem_codes_batch
    ON redeem_codes(batch_name, created_at);

CREATE TABLE IF NOT EXISTS redeem_redemptions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    code_hash TEXT NOT NULL,
    user_id TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'unknown',
    plan_id TEXT NOT NULL,
    redeemed_at TEXT NOT NULL,
    UNIQUE(code_hash, user_id),
    FOREIGN KEY (code_hash) REFERENCES redeem_codes(code_hash) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_redeem_redemptions_user
    ON redeem_redemptions(user_id, redeemed_at);

CREATE TABLE IF NOT EXISTS entitlement_transactions (
    transaction_id TEXT PRIMARY KEY,
    original_transaction_id TEXT,
    user_id TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'ios',
    product_id TEXT NOT NULL,
    environment TEXT NOT NULL DEFAULT 'production',
    purchased_at TEXT,
    expires_at TEXT,
    revoked_at TEXT,
    raw_jws_sha256 TEXT,
    created_at TEXT NOT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_entitlement_tx_user
    ON entitlement_transactions(user_id, created_at);

CREATE INDEX IF NOT EXISTS idx_entitlement_tx_orig
    ON entitlement_transactions(original_transaction_id);

CREATE TABLE IF NOT EXISTS user_daily_usage (
    user_id TEXT NOT NULL,
    day_utc TEXT NOT NULL,
    endpoint TEXT NOT NULL,
    count INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, day_utc, endpoint),
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS translation_cache (
    cache_key TEXT PRIMARY KEY,
    source_lang TEXT NOT NULL,
    target_lang TEXT NOT NULL,
    translation TEXT NOT NULL,
    hit_count INTEGER NOT NULL DEFAULT 1,
    updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_translation_cache_updated
    ON translation_cache(updated_at DESC);

CREATE TABLE IF NOT EXISTS billing_subscription_chains (
    provider TEXT NOT NULL DEFAULT 'app_store',
    original_transaction_id TEXT NOT NULL,
    owner_user_id TEXT NOT NULL,
    latest_transaction_id TEXT NOT NULL,
    product_id TEXT NOT NULL,
    environment TEXT NOT NULL DEFAULT 'production',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    PRIMARY KEY (provider, original_transaction_id),
    FOREIGN KEY (owner_user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_billing_chains_owner
    ON billing_subscription_chains(owner_user_id, updated_at);

CREATE TABLE IF NOT EXISTS billing_ownership_conflicts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    provider TEXT NOT NULL DEFAULT 'app_store',
    original_transaction_id TEXT NOT NULL,
    transaction_id TEXT NOT NULL,
    existing_owner_user_id TEXT NOT NULL,
    claiming_user_id TEXT NOT NULL,
    product_id TEXT NOT NULL,
    environment TEXT NOT NULL DEFAULT 'production',
    reason TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending_review',
    created_at TEXT NOT NULL,
    FOREIGN KEY (existing_owner_user_id) REFERENCES users(id) ON DELETE CASCADE,
    FOREIGN KEY (claiming_user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_billing_conflicts_orig
    ON billing_ownership_conflicts(provider, original_transaction_id, created_at);
