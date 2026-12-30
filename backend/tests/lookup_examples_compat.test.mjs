import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { handleRequest, normalizeExamplesPayload } from "../src/worker.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SEED_PATH = path.resolve(__dirname, "../seed_verified.sql");

function makeLookupEnv(rows) {
  return {
    DAILY_LOOKUP_LIMIT: "100",
    lookupRows: async () => rows
  };
}

async function postLookup(env, query, context = "") {
  const req = new Request("https://pangyi.test/v1/lookup", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ query, context })
  });
  const res = await handleRequest(req, env);
  return { status: res.status, body: await res.json() };
}

test("normalizeExamplesPayload handles bilingual [{ru, zh}], legacy [String], null/empty, and malformed JSON", () => {
  // 1. Bilingual object array (current seed_verified.sql format)
  const bi = normalizeExamplesPayload(JSON.stringify([
    { ru: "Я иду к врачу́.", zh: "我去看医生。" },
    { ru: "Врач принял пациента.", zh: "" }
  ]));
  assert.deepEqual(bi.examples, [
    "Я иду к врачу́. — 我去看医生。",
    "Врач принял пациента."
  ]);
  assert.deepEqual(bi.bilingualExamples, [
    { ru: "Я иду к врачу́.", zh: "我去看医生。" },
    { ru: "Врач принял пациента.", zh: "" }
  ]);

  // 2. Legacy string array
  const legacy = normalizeExamplesPayload(JSON.stringify([
    "Мы говорим по-русски. — 我们说俄语。",
    "Просто пример."
  ]));
  assert.deepEqual(legacy.examples, [
    "Мы говорим по-русски. — 我们说俄语。",
    "Просто пример."
  ]);
  assert.deepEqual(legacy.bilingualExamples, [
    { ru: "Мы говорим по-русски.", zh: "我们说俄语。" },
    { ru: "Просто пример.", zh: "" }
  ]);

  // 3. Null, empty string, empty array, non-array, malformed JSON
  for (const bad of [null, undefined, "", "[]", "{}", "not-json{", "[{\"ru\":\"\",\"zh\":\"\"}]", "123"]) {
    const out = normalizeExamplesPayload(bad);
    assert.deepEqual(out.examples, []);
    assert.deepEqual(out.bilingualExamples, []);
  }
});

test("/v1/lookup returns iOS-compatible string[] examples alongside bilingualExamples without dropping examples", async () => {
  const env = makeLookupEnv([
    {
      lexeme_id: "wikt_vrach",
      lemma: "врач",
      stressed_lemma: "врач",
      pos: "noun",
      gloss_zh: "医生；大夫",
      examples_json: JSON.stringify([{ ru: "Он идёт к врачу́.", zh: "他正去看医生。" }]),
      revision_url: "https://ru.wiktionary.org/wiki/%D0%B2%D1%80%D0%B0%D1%87",
      license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
      frequency_rank: 200,
      matched_surface: "врачу",
      matched_stressed_surface: "врачу\u0301",
      form_label_zh: "与格单数",
      gram_tags_json: JSON.stringify(["dat", "sg"])
    },
    {
      lexeme_id: "legacy_row",
      lemma: "врач",
      stressed_lemma: "врач",
      pos: "noun",
      gloss_zh: "旧格式测试词条",
      examples_json: JSON.stringify(["К врачу́ нужно записаться."]),
      revision_url: null,
      license_url: null,
      frequency_rank: 500,
      matched_surface: "врачу",
      matched_stressed_surface: "врачу\u0301",
      form_label_zh: "旧格式",
      gram_tags_json: "[]"
    },
    {
      lexeme_id: "malformed_row",
      lemma: "врач",
      stressed_lemma: "врач",
      pos: "noun",
      gloss_zh: "畸形JSON测试词条",
      examples_json: "{malformed",
      revision_url: null,
      license_url: null,
      frequency_rank: 900,
      matched_surface: "врачу",
      matched_stressed_surface: "врачу\u0301",
      form_label_zh: "畸形测试",
      gram_tags_json: "{bad"
    }
  ]);

  const { status, body } = await postLookup(env, "врачу", "Он идёт к врачу");
  assert.equal(status, 200);
  assert.equal(body.entries.length, 3);

  const primary = body.entries.find((e) => e.id.startsWith("wikt_vrach"));
  assert.ok(primary);
  assert.ok(Array.isArray(primary.examples));
  assert.equal(primary.examples.length, 1);
  assert.equal(typeof primary.examples[0], "string");
  assert.equal(primary.examples[0], "Он идёт к врачу́. — 他正去看医生。");
  assert.deepEqual(primary.bilingualExamples, [{ ru: "Он идёт к врачу́.", zh: "他正去看医生。" }]);

  const legacy = body.entries.find((e) => e.id.startsWith("legacy_row"));
  assert.ok(legacy);
  assert.deepEqual(legacy.examples, ["К врачу́ нужно записаться."]);

  const malformed = body.entries.find((e) => e.id.startsWith("malformed_row"));
  assert.ok(malformed);
  assert.deepEqual(malformed.examples, []);
  assert.deepEqual(malformed.bilingualExamples, []);
});

test("Every lexeme row in seed_verified.sql normalizes to valid non-crashing string[] examples", () => {
  const sql = fs.readFileSync(SEED_PATH, "utf8");
  const jsonMatches = [...sql.matchAll(/'(\[\{[\s\S]*?\}\])'/g)];
  assert.ok(jsonMatches.length > 0, "Expected bilingual examples_json entries in seed_verified.sql");
  for (const m of jsonMatches) {
    const unescaped = m[1].replace(/''/g, "'");
    const { examples, bilingualExamples } = normalizeExamplesPayload(unescaped);
    assert.ok(examples.length > 0, `Expected non-empty examples for ${unescaped}`);
    assert.ok(bilingualExamples.length > 0);
    for (const ex of examples) {
      assert.equal(typeof ex, "string");
      assert.ok(ex.length > 0);
    }
  }
});
