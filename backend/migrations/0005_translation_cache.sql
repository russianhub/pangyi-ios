-- Additive zero-Neuron translation cache for /v1/translate (SHA-256 keyed, zero PII / user IDs).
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
