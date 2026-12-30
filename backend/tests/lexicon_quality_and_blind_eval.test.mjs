import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { handleRequest } from "../src/worker.mjs";
import { loadPendingReviewIds, runImportDrill } from "../scripts/import_verified_lexemes.mjs";

const ROOT = path.resolve(fileURLToPath(new URL("../..", import.meta.url)));
const SCHEMA_SQL = path.join(ROOT, "backend/schema.sql");
const SEED_SQL = path.join(ROOT, "backend/seed_verified.sql");
const REVIEW_FIXTURE_SQL = path.join(ROOT, "backend/tests/fixtures/lexicon_review_queue_fixture.sql");
const TSV_PATH = path.join(ROOT, "docs/morphology-cases.tsv");
const COURSE_JSON_PATH = path.join(ROOT, "backend/data/morphology-course.json");
const DISAMBIGUATOR_PATH = path.join(ROOT, "backend/src/disambiguator.mjs");

function loadSeedViaPythonSqlite({ includeReviewFixture = false } = {}) {
  const py = `
import json, sqlite3, sys
conn = sqlite3.connect(":memory:")
for p in sys.argv[1:]:
    conn.executescript(open(p, encoding="utf-8").read())
conn.row_factory = sqlite3.Row
lexemes = [dict(r) for r in conn.execute("SELECT * FROM lexemes ORDER BY rowid").fetchall()]
forms = [dict(r) for r in conn.execute("SELECT * FROM word_forms ORDER BY rowid").fetchall()]
print(json.dumps({"lexemes": lexemes, "forms": forms}, ensure_ascii=False))
`;
  const args = ["-c", py, SCHEMA_SQL, SEED_SQL];
  if (includeReviewFixture) args.push(REVIEW_FIXTURE_SQL);
  const out = execFileSync("python3", args, {
    encoding: "utf8",
    maxBuffer: 16 * 1024 * 1024
  });
  return JSON.parse(out);
}

function makeLookupMockEnv(seedData) {
  const lexemeById = new Map(seedData.lexemes.map((l) => [l.id, l]));
  const formsByFolded = new Map();
  const formsByLexeme = new Map();
  for (const f of seedData.forms) {
    if (!formsByFolded.has(f.folded_surface)) formsByFolded.set(f.folded_surface, []);
    formsByFolded.get(f.folded_surface).push(f);
    if (!formsByLexeme.has(f.lexeme_id)) formsByLexeme.set(f.lexeme_id, []);
    formsByLexeme.get(f.lexeme_id).push(f);
  }
  const usage = new Map();

  return {
    DAILY_LOOKUP_LIMIT: "2000",
    DB: {
      prepare(sql) {
        let params = [];
        return {
          bind(...p) { params = p; return this; },
          async run() {
            if (sql.includes("INSERT INTO daily_usage")) {
              const key = `${params[0]}:${params[1]}`;
              const prev = usage.get(key) || 0;
              const limit = Number(params[2] ?? 2000);
              if (prev < limit) {
                usage.set(key, prev + 1);
                return { meta: { changes: 1 } };
              }
              return { meta: { changes: 0 } };
            }
            return { meta: { changes: 1 } };
          },
          async all() {
            if (sql.includes("FROM word_forms wf") && sql.includes("JOIN lexemes l")) {
              const folded = params[0];
              const matches = formsByFolded.get(folded) || [];
              const results = matches.map((wf) => {
                const l = lexemeById.get(wf.lexeme_id);
                return {
                  lexeme_id: l.id,
                  lemma: l.lemma,
                  stressed_lemma: l.stressed_lemma,
                  pos: l.pos,
                  gender: l.gender,
                  aspect: l.aspect,
                  gloss_zh: l.gloss_zh,
                  examples_json: l.examples_json,
                  revision_url: l.revision_url,
                  license_url: l.license_url,
                  frequency_rank: l.frequency_rank,
                  matched_surface: wf.surface,
                  folded_surface: wf.folded_surface,
                  matched_stressed_surface: wf.stressed_surface,
                  form_label_zh: wf.form_label_zh,
                  gram_tags_json: wf.gram_tags_json
                };
              });
              return { results };
            }
            if (sql.includes("FROM word_forms") && sql.includes("WHERE lexeme_id IN")) {
              const results = [];
              for (const lid of params) {
                for (const wf of formsByLexeme.get(lid) || []) {
                  results.push(wf);
                }
              }
              return { results };
            }
            return { results: [] };
          },
          async first() { return null; }
        };
      }
    }
  };
}

test("Item 2: production seed isolates 5 pending-review entries & passes 240-lexeme / 296-form quality gate", () => {
  const pendingIds = loadPendingReviewIds();
  assert.equal(pendingIds.size, 5, "Expected 5 pending-review entries in docs/lexicon_review_queue.tsv");
  const { lexemes, forms } = loadSeedViaPythonSqlite({ includeReviewFixture: false });
  assert.equal(lexemes.length, 240, "Expected 240 production-verified lexemes (5 pending-review isolated)");
  assert.equal(forms.length, 296, "Expected 296 production-verified word forms");
  for (const l of lexemes) {
    assert.equal(pendingIds.has(l.id), false, `Pending-review entry leaked into production seed_verified.sql: ${l.id}`);
  }
  // Verify production import drill rejects pending-review IDs
  for (const pid of pendingIds) {
    const res = runImportDrill([], [{
      id: pid,
      lemma: "тест",
      stressed_lemma: "тест",
      pos: "noun",
      gloss_zh: "测试",
      revision_url: "https://ru.wiktionary.org/wiki/%D1%82%D0%B5%D1%81%D1%82",
      license_url: "https://creativecommons.org/licenses/by-sa/4.0/"
    }]);
    assert.equal(res.committed, false, `Production import must reject pending-review ID: ${pid}`);
    assert.equal(res.rolledBack, true);
  }

  const BAD_STRESS = /(?<![АЕЁИОУЫЭЮЯаеёиоуыэюя])\u0301/;
  const VOWELS = /[аеёиоуыэюяАЕЁИОУЫЭЮЯ]/g;
  let placeholderCount = 0;
  let wikiArtifactCount = 0;
  let missingStressCount = 0;
  let missingExampleCount = 0;

  for (const l of lexemes) {
    if (/俄语词条|placeholder|TODO/i.test(l.gloss_zh)) placeholderCount += 1;
    if (/#::|〔|～|打開|忘記/.test(l.gloss_zh)) wikiArtifactCount += 1;
    assert.equal(BAD_STRESS.test(l.stressed_lemma), false, `Misplaced U+0301 on ${l.id}: ${l.stressed_lemma}`);
    const vowels = l.lemma.match(VOWELS) || [];
    if (vowels.length >= 2 && !l.lemma.toLowerCase().includes("ё") && !l.stressed_lemma.includes("\u0301")) {
      missingStressCount += 1;
    }
    const examples = JSON.parse(l.examples_json || "[]");
    if (!Array.isArray(examples) || examples.length === 0 || !examples[0].ru || !examples[0].zh) {
      missingExampleCount += 1;
    }
    assert.match(l.revision_url, /^https:\/\/ru\.wiktionary\.org\/wiki\//, `Invalid provenance URL on ${l.id}`);
    assert.equal(l.license_url, "https://creativecommons.org/licenses/by-sa/4.0/");
  }

  assert.equal(placeholderCount, 0, `Remaining placeholder glosses: ${placeholderCount}/${lexemes.length}`);
  assert.equal(wikiArtifactCount, 0, `Remaining wiki artifacts: ${wikiArtifactCount}`);
  assert.equal(missingStressCount, 0, `Multi-syllable lemmas missing U+0301: ${missingStressCount}`);
  assert.equal(missingExampleCount, 0, `Lexemes missing bilingual examples: ${missingExampleCount}`);

  // Verify specific homograph & POS fixes
  const byId = new Map(lexemes.map((l) => [l.id, l]));
  assert.equal(byId.get("pangyi_dom").pos, "noun");
  assert.equal(byId.get("pangyi_doma_adv").pos, "adv");
  assert.equal(byId.get("pangyi_doma_adv").stressed_lemma, "до́ма");
  assert.equal(byId.get("pangyi_khoroshiy").pos, "adj");
  assert.equal(byId.get("pangyi_svoy").pos, "pron");
  assert.equal(byId.get("pangyi_zashifrovannyy").pos, "adj");
  assert.ok(forms.some((f) => f.lexeme_id === "ruwikt_vrach" && f.surface === "врачу" && f.form_label_zh === "与格单数"));
});

test("Item 2: all 300 morphology-cases.tsv rows pass live /v1/lookup disambiguation (Node 18/22)", async () => {
  const seedData = loadSeedViaPythonSqlite({ includeReviewFixture: true });
  const env = makeLookupMockEnv(seedData);
  const [headerLine, ...lines] = fs.readFileSync(TSV_PATH, "utf8").trimEnd().split(/\r?\n/);
  const headers = headerLine.split("\t");
  const rows = lines.filter(Boolean).map((line) => {
    const cols = line.split("\t");
    return Object.fromEntries(headers.map((h, i) => [h, cols[i]]));
  });
  assert.equal(rows.length, 300);

  for (const row of rows) {
    const res = await handleRequest(
      new Request("https://eval.invalid/v1/lookup", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ query: row.form, context: row.context })
      }),
      env
    );
    assert.equal(res.status, 200, `Row ${row.id} failed HTTP`);
    const { entries } = await res.json();
    const top = entries[0];
    assert.equal(top?.lemma, row.expected_lemma, `Row ${row.id} lemma mismatch`);
    assert.equal(top?.stress, row.expected_stress, `Row ${row.id} stress mismatch`);
    const parts = row.expected_analysis.split("；");
    const expectedLabel = parts.pop();
    for (const sense of parts) {
      assert.ok(top?.gloss.includes(sense.replace(/义$/, "")), `Row ${row.id} sense mismatch: ${top?.gloss}`);
    }
    assert.ok(top?.forms?.some((f) => f.label === expectedLabel), `Row ${row.id} form label mismatch`);
  }
});

test("Item 2: independent unseen-context blind morphology test checks gloss, POS, stress, sense, and inflection", async () => {
  const seedData = loadSeedViaPythonSqlite();
  const env = makeLookupMockEnv(seedData);
  const tsvText = fs.readFileSync(TSV_PATH, "utf8");

  // 16 brand-new unseen sentences NOT in docs/morphology-cases.tsv
  const blindCases = [
    { query: "дома", context: "В воскресенье вся семья остаётся дома.", lemma: "дома", pos: "adv", stress: "до́ма", glossContains: "在家", formLabel: "副词（在家）" },
    { query: "дома", context: "Вдоль набережной стоят высокие дома.", lemma: "дом", pos: "noun", stress: "дома́", glossContains: "房屋", formLabel: "主格复数" },
    { query: "замок", context: "Туристы фотографируют древний замок на холме.", lemma: "замок", pos: "noun", stress: "за́мок", glossContains: "城堡", formLabel: "宾格单数" },
    { query: "замок", context: "Мастер быстро починил дверной замок.", lemma: "замок", pos: "noun", stress: "замо́к", glossContains: "门锁", formLabel: "主格单数" },
    { query: "муку", context: "Пекарь просеял пшеничную муку для хлеба.", lemma: "мука", pos: "noun", stress: "муку́", glossContains: "面粉", formLabel: "宾格单数" },
    { query: "муку", context: "Герой романа пережил душевную муку.", lemma: "мука", pos: "noun", stress: "му́ку", glossContains: "痛苦", formLabel: "宾格单数" },
    { query: "стоит", context: "Сколько сегодня стоит билет до Казани?", lemma: "стоить", pos: "verb", stress: "сто́ит", glossContains: "价值", formLabel: "现在时第三人称单数" },
    { query: "стоит", context: "Рядом с вокзалом стоит новая гостиница.", lemma: "стоять", pos: "verb", stress: "стои́т", glossContains: "站立", formLabel: "现在时第三人称单数" },
    { query: "стали", context: "Через год коллеги стали близкими друзьями.", lemma: "стать", pos: "verb", stress: "ста́ли", glossContains: "成为", formLabel: "过去时复数" },
    { query: "стали", context: "Корпус прибора изготовлен из прочной стали.", lemma: "сталь", pos: "noun", stress: "ста́ли", glossContains: "钢", formLabel: "属格单数" },
    { query: "окна", context: "После дождя все окна в офисе открыты.", lemma: "окно", pos: "noun", stress: "о́кна", glossContains: "窗户", formLabel: "主格复数" },
    { query: "окна", context: "Письменный стол стоит прямо у окна.", lemma: "окно", pos: "noun", stress: "окна́", glossContains: "窗户", formLabel: "属格单数" },
    { query: "врачу", context: "Пациент подробно рассказал врачу о симптомах.", lemma: "врач", pos: "noun", stress: "врачу́", glossContains: "医生", formLabel: "与格单数" },
    { query: "лучше", context: "Сегодня связь работает намного лучше.", lemma: "хороший", pos: "adj", stress: "лу́чше", glossContains: "好", formLabel: "异干比较级/副词" },
    { query: "декларации", context: "Без таможенной декларации груз не выпустят.", lemma: "декларация", pos: "noun", stress: "деклара́ции", glossContains: "报关单", formLabel: "属格单数（报关）" },
    { query: "зашифрована", context: "Резервная копия базы надёжно зашифрована.", lemma: "зашифрованный", pos: "adj", stress: "зашифро́вана", glossContains: "已加密", formLabel: "短尾被动形动词阴性" }
  ];

  for (const bc of blindCases) {
    assert.equal(tsvText.includes(bc.context), false, `Blind test sentence must NOT appear in morphology-cases.tsv: ${bc.context}`);
    const res = await handleRequest(
      new Request("https://eval.invalid/v1/lookup", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ query: bc.query, context: bc.context })
      }),
      env
    );
    assert.equal(res.status, 200);
    const { entries } = await res.json();
    const top = entries[0];
    assert.ok(top, `No lookup entry for blind case: ${bc.query}`);
    assert.equal(top.lemma, bc.lemma, `Blind lemma mismatch for "${bc.context}"`);
    const matchedLexeme = seedData.lexemes.find((l) => top.id.startsWith(l.id + "_") || l.lemma === top.lemma && l.gloss_zh === top.gloss);
    assert.ok(matchedLexeme, `Could not resolve backing lexeme for "${bc.context}"`);
    assert.equal(matchedLexeme.pos, bc.pos, `Blind POS mismatch for "${bc.context}"`);
    assert.equal(top.stress, bc.stress, `Blind stress mismatch for "${bc.context}"`);
    assert.ok(top.gloss.includes(bc.glossContains), `Blind gloss mismatch for "${bc.context}": got "${top.gloss}"`);
    assert.equal(/俄语词条/.test(top.gloss), false, `Placeholder gloss leaked on "${bc.query}"`);
    assert.ok(
      top.forms?.some((f) => f.surface === bc.query && f.label === bc.formLabel),
      `Blind inflection mismatch for "${bc.context}": expected ${bc.formLabel}, got ${JSON.stringify(top.forms)}`
    );
  }
});

function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function seededShuffle(items, seed) {
  const copy = items.slice();
  const rng = mulberry32(seed);
  for (let i = copy.length - 1; i > 0; i -= 1) {
    const j = Math.floor(rng() * (i + 1));
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

test("Item 2: NEW order-independent blind morphology test (20 unseen contexts, zero overlap, seeded shuffles)", async () => {
  const seedData = loadSeedViaPythonSqlite({ includeReviewFixture: false });
  const tsvText = fs.readFileSync(TSV_PATH, "utf8");
  const courseText = fs.readFileSync(COURSE_JSON_PATH, "utf8");
  const seedText = fs.readFileSync(SEED_SQL, "utf8");
  const disambText = fs.readFileSync(DISAMBIGUATOR_PATH, "utf8");

  // 20 completely fresh unseen sentences not in TSV, course JSON, seed examples, or disambiguator rules
  const independentBlindCases = [
    { id: "ob-01", query: "дома", context: "В метель путники предпочли остаться дома у печки.", lemma: "дома", stress: "до́ма", formLabel: "副词（在家）" },
    { id: "ob-02", query: "дома", context: "В старом квартале отреставрировали купеческие дома.", lemma: "дом", stress: "дома́", formLabel: "主格复数" },
    { id: "ob-03", query: "замок", context: "На открытке изображён средневековый замок над рекой.", lemma: "замок", stress: "за́мок", formLabel: "宾格单数" },
    { id: "ob-04", query: "замок", context: "Слесарь установил надёжный металлический замок на калитку.", lemma: "замок", stress: "замо́к", formLabel: "主格单数" },
    { id: "ob-05", query: "муку", context: "Кондитер добавил ржаную муку в тесто для пряников.", lemma: "мука", stress: "муку́", formLabel: "宾格单数" },
    { id: "ob-06", query: "муку", context: "Трудно описать ту невыносимую муку ожидания.", lemma: "мука", stress: "му́ку", formLabel: "宾格单数" },
    { id: "ob-07", query: "стоит", context: "Уточните на кассе, сколько стоит абонемент на месяц.", lemma: "стоить", stress: "сто́ит", formLabel: "现在时第三人称单数" },
    { id: "ob-08", query: "стоит", context: "У входа в музей стоит бронзовый памятник поэту.", lemma: "стоять", stress: "стои́т", formLabel: "现在时第三人称单数" },
    { id: "ob-09", query: "стали", context: "Выпускники университета стали ведущими инженерами завода.", lemma: "стать", stress: "ста́ли", formLabel: "过去时复数" },
    { id: "ob-10", query: "стали", context: "Клинок изготовлен из закалённой нержавеющей стали.", lemma: "сталь", stress: "ста́ли", formLabel: "属格单数" },
    { id: "ob-11", query: "окна", context: "Весной в аудитории широко распахнули все окна.", lemma: "окно", stress: "о́кна", formLabel: "主格复数" },
    { id: "ob-12", query: "окна", context: "Кот любит дремать на подоконнике у окна.", lemma: "окно", stress: "окна́", formLabel: "属格单数" },
    { id: "ob-13", query: "пила", context: "После пробежки спортсменка медленно пила прохладную воду.", lemma: "пить", stress: "пила́", formLabel: "过去时阴性单数" },
    { id: "ob-14", query: "пила", context: "На верстаке в мастерской лежит острая ручная пила.", lemma: "пила", stress: "пила́", formLabel: "主格单数" },
    { id: "ob-15", query: "врачу", context: "После обследования спортсмен обратился к спортивному врачу.", lemma: "врач", stress: "врачу́", formLabel: "与格单数" },
    { id: "ob-16", query: "лучше", context: "После настройки микрофона звук стал заметно лучше.", lemma: "хороший", stress: "лу́чше", formLabel: "异干比较级/副词" },
    { id: "ob-17", query: "книги", context: "На верхней полке архива хранились редкие книги.", lemma: "книга", stress: "кни́ги", formLabel: "主格复数" },
    { id: "ob-18", query: "книгами", context: "Студенты охотно обменивались редкими книгами на семинаре.", lemma: "книга", stress: "кни́гами", formLabel: "工具格复数" },
    { id: "ob-19", query: "декларации", context: "Инспектор проверил все графы таможенной декларации.", lemma: "декларация", stress: "деклара́ции", formLabel: "属格单数（报关）" },
    { id: "ob-20", query: "зашифрована", context: "Вся переписка в архиве надёжно зашифрована.", lemma: "зашифрованный", stress: "зашифро́вана", formLabel: "短尾被动形动词阴性" }
  ];

  // Automated zero-overlap check against training/eval/course/seed/rules corpora
  for (const bc of independentBlindCases) {
    assert.equal(tsvText.includes(bc.context), false, `Overlap with morphology-cases.tsv: ${bc.id}`);
    assert.equal(courseText.includes(bc.context), false, `Overlap with morphology-course.json: ${bc.id}`);
    assert.equal(seedText.includes(bc.context), false, `Overlap with seed_verified.sql: ${bc.id}`);
    assert.equal(disambText.includes(bc.context), false, `Overlap with disambiguator.mjs: ${bc.id}`);
  }

  // Run in original order, reversed order, and 3 deterministic seeded shuffles
  const orderings = [
    { name: "original", cases: independentBlindCases },
    { name: "reversed", cases: independentBlindCases.slice().reverse() },
    { name: "seed-42", cases: seededShuffle(independentBlindCases, 42) },
    { name: "seed-202604", cases: seededShuffle(independentBlindCases, 202604) },
    { name: "seed-99991", cases: seededShuffle(independentBlindCases, 99991) }
  ];

  const baselineById = new Map();
  for (const ordering of orderings) {
    const env = makeLookupMockEnv(seedData);
    for (const bc of ordering.cases) {
      const res = await handleRequest(
        new Request("https://eval.invalid/v1/lookup", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ query: bc.query, context: bc.context })
        }),
        env
      );
      assert.equal(res.status, 200, `[${ordering.name}] HTTP failure on ${bc.id}`);
      const { entries } = await res.json();
      const top = entries[0];
      assert.ok(top, `[${ordering.name}] Missing lookup result on ${bc.id}`);
      assert.equal(top.lemma, bc.lemma, `[${ordering.name}] Lemma mismatch on ${bc.id}: got ${top.lemma}`);
      assert.equal(top.stress, bc.stress, `[${ordering.name}] Stress mismatch on ${bc.id}: got ${top.stress}`);
      assert.ok(
        top.forms?.some((f) => f.label === bc.formLabel),
        `[${ordering.name}] Form label mismatch on ${bc.id}: expected ${bc.formLabel}, got ${JSON.stringify(top.forms)}`
      );
      const signature = `${top.id}|${top.lemma}|${top.stress}`;
      if (!baselineById.has(bc.id)) {
        baselineById.set(bc.id, signature);
      } else {
        assert.equal(signature, baselineById.get(bc.id), `[${ordering.name}] Order-dependent drift on ${bc.id}`);
      }
    }
  }
});

test("Item 2: production seed alone reports exact 5 pending-review gaps (57,140,208,235,248) and eval_morphology.mjs splits prod vs test-ext reports", async () => {
  const evalScript = fs.readFileSync(path.join(ROOT, "backend/scripts/eval_morphology.mjs"), "utf8");
  assert.ok(evalScript.includes("PRODUCTION_SEED_ONLY"), "eval_morphology.mjs must report PRODUCTION_SEED_ONLY separately");
  assert.ok(evalScript.includes("TEST_EXTENSION_FIXTURE"), "eval_morphology.mjs must report TEST_EXTENSION_FIXTURE separately");
  assert.ok(evalScript.includes("PROD_MISSED_IDS="), "eval_morphology.mjs must print explicit PROD_MISSED_IDS");

  const prodData = loadSeedViaPythonSqlite({ includeReviewFixture: false });
  const env = makeLookupMockEnv(prodData);
  const tsvLines = fs.readFileSync(TSV_PATH, "utf8").trimEnd().split(/\r?\n/).slice(1).filter(Boolean);

  const prodMissed = [];
  for (const line of tsvLines) {
    const [id, context, form, expectedLemma, expectedAnalysis, expectedStress] = line.split("\t");
    const req = new Request("https://eval.invalid/v1/lookup", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ query: form, context }),
    });
    const res = await handleRequest(req, env);
    assert.equal(res.status, 200);
    const { entries } = await res.json();
    const top = entries[0];
    const parts = expectedAnalysis.split("；");
    const expectedLabel = parts.pop();
    const matchesSense = parts.every((s) => top?.gloss?.includes(s.replace(/义$/, "")));
    const matchesAnalysis = Boolean(matchesSense && top?.forms?.some((f) => f.label === expectedLabel));
    if (top?.lemma !== expectedLemma || top?.stress !== expectedStress || !matchesAnalysis) {
      prodMissed.push(id);
    }
  }
  assert.deepEqual(prodMissed, ["57", "140", "208", "235", "248"]);
});
