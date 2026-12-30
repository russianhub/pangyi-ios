# Pangyi Verified Lexicon Provenance & Audit Policy

## Source & License
- **Primary lexical reference**: Russian Wiktionary (`https://ru.wiktionary.org/wiki/<lemma>`), licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- **Chinese glosses & bilingual examples**: Curated in-repo for Pangyi learners (CC BY-SA 4.0 compatible attribution retained in `lexemes.revision_url` and `lexemes.license_url` for every row in `backend/seed_verified.sql`).

## Round-3 Quality Audit Summary (`backend/seed_verified.sql`)
- **Total lexemes**: `245` (`244` original + `1` clean homograph split: `pangyi_dom` noun `дом` vs `pangyi_doma_adv` adverb `до́ма`).
- **Total word forms**: `301` (`word_forms` rows).
- **Placeholder glosses (`俄语词条`)**: `206` before audit -> **`0`** after audit (enforced by automated gate in `backend/tests/lexicon_quality_and_blind_eval.test.mjs`).
- **Raw Wiktionary markup / Traditional Chinese artifacts**: `15` cleaned -> **`0`** remaining.
- **POS corrections**:
  - `pangyi_dom`: `adv` -> `noun` (`дом`, masculine); adverbial `до́ма` split into `pangyi_doma_adv` (`adv`, `до́ма`).
  - `pangyi_khoroshiy`: `adv` -> `adj` (`хоро́ший`).
  - `pangyi_svoy`: `verb` -> `pron` (`свой`).
  - `pangyi_zashifrovannyy`, `pangyi_ustranyonnyy`, `pangyi_ochishchennyy`, `pangyi_zapreshchyonnyy`: `verb` -> `adj` (passive past participles).
- **Stress & examples**: Every multi-syllable lemma without `ё` carries a validated `U+0301` acute mark strictly on a Cyrillic vowel; every lexeme includes at least one stressed Russian + Chinese example sentence in `examples_json`.

## Isolated Review Queue
Domain-specific trade/technical terms and homograph boundary cases that warrant periodic native-speaker / lexicographer verification are tracked in `docs/lexicon_review_queue.tsv` without polluting production seed glosses with placeholders.

## Round-4 Quarantine Isolation (`backend/seed_verified.sql` vs Test Fixtures)
- **Production verified seed (`backend/seed_verified.sql`)**: **240 lexemes / 296 word forms**, 0 pending-review entries, 0 placeholder glosses, 100% `U+0301` stress on multi-syllable lemmas, 100% bilingual `{ru, zh}` examples, 100% `https://ru.wiktionary.org/wiki/...` + `CC BY-SA 4.0` attribution.
- **Quarantined pending-review queue (`docs/lexicon_review_queue.tsv`)**: The 5 pending-review entries (`pangyi_invoys`, `pangyi_palleta`, `pangyi_broker`, `pangyi_rekvizity`, `pangyi_tetradka`) have been removed from `backend/seed_verified.sql`, moved to `backend/tests/fixtures/lexicon_review_queue_fixture.sql` for evaluation-only loading, and blocked from production import by `backend/scripts/import_verified_lexemes.mjs` (`loadPendingReviewIds`).
