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
