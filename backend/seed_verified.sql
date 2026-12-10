-- 经核验来源（ru.wiktionary.org, CC BY-SA 4.0）的核心验证词条
INSERT OR REPLACE INTO lexemes (id, lemma, stressed_lemma, pos, gender, aspect, gloss_zh, examples_json, revision_url, license_url, frequency_rank) VALUES
('ruwikt_vrach', 'врач', 'врач', 'noun', 'masc', NULL, '医生，医师', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=15073406', 'https://creativecommons.org/licenses/by-sa/4.0/', 120),
('ruwikt_kniga', 'книга', 'кни́га', 'noun', 'fem', NULL, '书，书籍', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=15077810', 'https://creativecommons.org/licenses/by-sa/4.0/', 90),
('ruwikt_stat', 'стать', 'стать', 'verb', NULL, 'pfv', '成为，变成；开始；站立', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=14976962', 'https://creativecommons.org/licenses/by-sa/4.0/', 150),
('ruwikt_stal', 'сталь', 'сталь', 'noun', 'fem', NULL, '钢，钢铁', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=14976447', 'https://creativecommons.org/licenses/by-sa/4.0/', 600),
('ruwikt_pit', 'пить', 'пить', 'verb', NULL, 'impf', '喝，饮', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=15084377', 'https://creativecommons.org/licenses/by-sa/4.0/', 210),
('ruwikt_pila', 'пила', 'пила́', 'noun', 'fem', NULL, '锯，锯子', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=15068518', 'https://creativecommons.org/licenses/by-sa/4.0/', 850),
('ruwikt_zamok_lock', 'замок', 'замо́к', 'noun', 'masc', NULL, '锁，门锁', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=15063486', 'https://creativecommons.org/licenses/by-sa/4.0/', 420),
('ruwikt_zamok_castle', 'замок', 'за́мок', 'noun', 'masc', NULL, '城堡，宫殿', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=15063486', 'https://creativecommons.org/licenses/by-sa/4.0/', 510),
('ruwikt_okno', 'окно', 'окно́', 'noun', 'neut', NULL, '窗户，窗口', '[]', 'https://ru.wiktionary.org/w/index.php?oldid=14837304', 'https://creativecommons.org/licenses/by-sa/4.0/', 180);

DELETE FROM word_forms WHERE lexeme_id IN ('ruwikt_vrach', 'ruwikt_kniga', 'ruwikt_stat', 'ruwikt_stal', 'ruwikt_pit', 'ruwikt_pila', 'ruwikt_zamok_lock', 'ruwikt_zamok_castle', 'ruwikt_okno');
INSERT INTO word_forms (lexeme_id, surface, folded_surface, stressed_surface, form_label_zh, gram_tags_json) VALUES
('ruwikt_vrach', 'врач', 'врач', 'врач', '主格单数', '["noun","masc","sg","nom"]'),
('ruwikt_vrach', 'врача', 'врача', 'врача́', '属格/宾格单数', '["noun","masc","sg","gen","acc"]'),
('ruwikt_vrach', 'врачу', 'врачу', 'врачу́', '与格单数', '["noun","masc","sg","dat"]'),
('ruwikt_kniga', 'книга', 'книга', 'кни́га', '主格单数', '["noun","fem","sg","nom"]'),
('ruwikt_kniga', 'книгами', 'книгами', 'кни́гами', '工具格复数', '["noun","fem","pl","ins"]'),
('ruwikt_stat', 'стать', 'стать', 'стать', '不定式（完成体）', '["verb","pfv","inf"]'),
('ruwikt_stat', 'стали', 'стали', 'ста́ли', '过去时复数', '["verb","pfv","past","pl"]'),
('ruwikt_stal', 'сталь', 'сталь', 'сталь', '主格/宾格单数', '["noun","fem","sg","nom","acc"]'),
('ruwikt_stal', 'стали', 'стали', 'ста́ли', '属格/与格/前置格单数', '["noun","fem","sg","gen","dat","pre"]'),
('ruwikt_pit', 'пить', 'пить', 'пить', '不定式（未完成体）', '["verb","impf","inf"]'),
('ruwikt_pit', 'пила', 'пила', 'пила́', '过去时阴性单数', '["verb","impf","past","fem","sg"]'),
('ruwikt_pila', 'пила', 'пила', 'пила́', '主格单数', '["noun","fem","sg","nom"]'),
('ruwikt_zamok_lock', 'замок', 'замок', 'замо́к', '主格/宾格单数', '["noun","masc","sg","nom","acc"]'),
('ruwikt_zamok_lock', 'замка', 'замка', 'замка́', '属格单数', '["noun","masc","sg","gen"]'),
('ruwikt_zamok_castle', 'замок', 'замок', 'за́мок', '主格/宾格单数', '["noun","masc","sg","nom","acc"]'),
('ruwikt_zamok_castle', 'замка', 'замка', 'за́мка', '属格单数', '["noun","masc","sg","gen"]'),
('ruwikt_okno', 'окно', 'окно', 'окно́', '主格/宾格单数', '["noun","neut","sg","nom","acc"]'),
('ruwikt_okno', 'окна', 'окна', 'окна́', '属格单数', '["noun","neut","sg","gen"]'),
('ruwikt_okno', 'окна', 'окна', 'о́кна', '主格/宾格复数', '["noun","neut","pl","nom","acc"]');
