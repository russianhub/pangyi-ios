-- Migration 0004: Commercialization Entitlements, Redeem Codes, StoreKit 2 Transactions & Tiered Quotas
-- Safe additive migration: creates new tables & indexes without altering or deleting any existing user data.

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
