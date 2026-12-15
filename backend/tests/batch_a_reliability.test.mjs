import test from "node:test";
import assert from "node:assert/strict";
import {
  CORPUS_SCOPE_NOTICE,
  normalizeLexemeKey,
  validateVerifiedEntry,
  runImportDrill
} from "../scripts/import_verified_lexemes.mjs";

const BASE_ROWS = [
  {
    id: "lex-zamok-castle",
    lemma: "замок",
    stressed_lemma: "за\u0301мок",
    pos: "noun",
    gloss_zh: "城堡",
    revision_url: "https://ru.wiktionary.org/wiki/замок?oldid=1",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/"
  }
];

test("verified lexeme import preserves polysemous senses and deduplicates identical (lemma, gloss_zh)", () => {
  const incoming = [
    {
      id: "lex-zamok-castle-dup",
      lemma: "ЗА\u0301МОК",
      stressed_lemma: "за\u0301мок",
      pos: "noun",
      gloss_zh: "城堡",
      revision_url: "https://ru.wiktionary.org/wiki/замок?oldid=2",
      license_url: "https://creativecommons.org/licenses/by-sa/4.0/"
    },
    {
      id: "lex-zamok-lock",
      lemma: "замок",
      stressed_lemma: "замо\u0301к",
      pos: "noun",
      gloss_zh: "门锁",
      revision_url: "https://ru.wiktionary.org/wiki/замок?oldid=3",
      license_url: "https://creativecommons.org/licenses/by-sa/4.0/"
    }
  ];

  const result = runImportDrill(BASE_ROWS, incoming);
  assert.equal(result.committed, true);
  assert.equal(result.rolledBack, false);
  assert.equal(result.inserted, 1);
  assert.equal(result.skippedDuplicates, 1);
  assert.equal(result.totalCount, 2);
  assert.match(result.scope, /verified_subset_only/);
  assert.equal(CORPUS_SCOPE_NOTICE, result.scope);
});

test("verified lexeme import rolls back cleanly on invalid source URL or simulated mid-batch failure", () => {
  const invalidIncoming = [
    {
      id: "lex-ok",
      lemma: "книга",
      stressed_lemma: "кни\u0301га",
      pos: "noun",
      gloss_zh: "书",
      revision_url: "https://ru.wiktionary.org/wiki/книга?oldid=1",
      license_url: "https://creativecommons.org/licenses/by-sa/4.0/"
    },
    {
      id: "lex-bad",
      lemma: "окно",
      stressed_lemma: "окно\u0301",
      pos: "noun",
      gloss_zh: "窗户",
      revision_url: "https://untrusted.invalid/okno",
      license_url: "https://creativecommons.org/licenses/by-sa/4.0/"
    }
  ];

  const badResult = runImportDrill(BASE_ROWS, invalidIncoming);
  assert.equal(badResult.committed, false);
  assert.equal(badResult.rolledBack, true);
  assert.equal(badResult.totalCount, BASE_ROWS.length);
  assert.equal(badResult.rows.length, BASE_ROWS.length);

  const simFail = runImportDrill(BASE_ROWS, [invalidIncoming[0]], { simulateFailureAfter: 0 });
  assert.equal(simFail.committed, false);
  assert.equal(simFail.rolledBack, true);
  assert.equal(simFail.totalCount, BASE_ROWS.length);
});

test("normalizeLexemeKey strips acute accent and normalizes case", () => {
  assert.equal(normalizeLexemeKey("КНИ\u0301ГА", "书"), "книга::书");
  assert.deepEqual(validateVerifiedEntry(BASE_ROWS[0]), []);
});
