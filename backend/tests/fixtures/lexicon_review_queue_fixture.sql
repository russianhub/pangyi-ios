-- TEST-ONLY FIXTURE: Pending-review entries isolated from production backend/seed_verified.sql
-- Source queue: docs/lexicon_review_queue.tsv (status = pending_linguist_review)
-- Loaded ONLY by evaluation/test harnesses (never imported into production D1 or offline packs).

INSERT OR REPLACE INTO lexemes (
  id, lemma, stressed_lemma, pos, gender, aspect, gloss_zh, examples_json, revision_url, license_url, frequency_rank
) VALUES
('pangyi_invoys', 'инвойс', 'инво́йс', 'noun', 'masc', NULL, '商业发票，货单', '[{"ru": "Пришли́те инво́йс на опла́ту.", "zh": "请发来付款发票。"}]', 'https://ru.wiktionary.org/wiki/инвойс', 'https://creativecommons.org/licenses/by-sa/4.0/', 200),
('pangyi_rekvizity', 'реквизиты', 'реквизи́ты', 'noun', 'masc', NULL, '银行账户及公司开票信息（复数）', '[{"ru": "Пришли́те банковские реквизи́ты.", "zh": "请发送银行账户信息。"}]', 'https://ru.wiktionary.org/wiki/реквизиты', 'https://creativecommons.org/licenses/by-sa/4.0/', 200),
('pangyi_tetradka', 'тетрадка', 'тетра́дка', 'noun', 'fem', NULL, '小本子，练习本（口语）', '[{"ru": "Запи́ски лежали́ в тетра́дке.", "zh": "笔记放在小本子里。"}]', 'https://ru.wiktionary.org/wiki/тетрадка', 'https://creativecommons.org/licenses/by-sa/4.0/', 200),
('pangyi_palleta', 'паллета', 'палле́та', 'noun', 'fem', NULL, '托盘，货盘，栈板', '[{"ru": "На скла́де два́дцать палле́т.", "zh": "仓库里有二十个托盘。"}]', 'https://ru.wiktionary.org/wiki/паллета', 'https://creativecommons.org/licenses/by-sa/4.0/', 200),
('pangyi_broker', 'брокер', 'бро́кер', 'noun', 'masc', NULL, '报关行，经纪人，代理商', '[{"ru": "Тамо́женный бро́кер подгото́вил паке́т.", "zh": "报关代理准备好了材料。"}]', 'https://ru.wiktionary.org/wiki/брокер', 'https://creativecommons.org/licenses/by-sa/4.0/', 200);

INSERT INTO word_forms (
  lexeme_id, surface, folded_surface, stressed_surface, form_label_zh, gram_tags_json
) VALUES
('pangyi_invoys', 'инвойса', 'инвойса', 'инво́йса', '属格单数（商务）', '["noun", "sg", "gen"]'),
('pangyi_rekvizity', 'реквизитов', 'реквизитов', 'реквизи́тов', '复数属格（财务）', '["noun", "pl", "gen", "invoice"]'),
('pangyi_tetradka', 'тетрадки', 'тетрадки', 'тетра́дки', '阴性复数宾格', '["noun", "pl", "fem", "acc"]'),
('pangyi_palleta', 'паллете', 'паллете', 'палле́те', '前置格单数（物流）', '["noun", "sg", "pre"]'),
('pangyi_broker', 'брокером', 'брокером', 'бро́кером', '工具格单数（清关）', '["noun", "sg", "ins"]');
