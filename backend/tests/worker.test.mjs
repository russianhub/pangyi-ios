import test from "node:test";
import assert from "node:assert/strict";
import { handleRequest } from "../src/worker.mjs";
import { foldYo } from "../src/disambiguator.mjs";

const SAMPLE_ROWS = [
  {
    lexeme_id: "ruwikt_vrach",
    lemma: "врач",
    stressed_lemma: "врач",
    pos: "noun",
    gloss_zh: "医生，医师",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15073406",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 120,
    matched_surface: "врачу",
    matched_stressed_surface: "врачу́",
    form_label_zh: "与格单数",
    gram_tags_json: '["noun","masc","sg","dat"]'
  },
  {
    lexeme_id: "ruwikt_stat",
    lemma: "стать",
    stressed_lemma: "стать",
    pos: "verb",
    gloss_zh: "成为，变成",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=14976962",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 150,
    matched_surface: "стали",
    matched_stressed_surface: "ста́ли",
    form_label_zh: "过去时复数",
    gram_tags_json: '["verb","pfv","past","pl"]'
  },
  {
    lexeme_id: "ruwikt_stal",
    lemma: "сталь",
    stressed_lemma: "сталь",
    pos: "noun",
    gloss_zh: "钢，钢铁",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=14976447",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 600,
    matched_surface: "стали",
    matched_stressed_surface: "ста́ли",
    form_label_zh: "属格/与格/前置格单数",
    gram_tags_json: '["noun","fem","sg","gen","dat","pre"]'
  },
  {
    lexeme_id: "ruwikt_pit",
    lemma: "пить",
    stressed_lemma: "пить",
    pos: "verb",
    gloss_zh: "喝，饮",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15084377",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 210,
    matched_surface: "пила",
    matched_stressed_surface: "пила́",
    form_label_zh: "过去时阴性单数",
    gram_tags_json: '["verb","impf","past","fem","sg"]'
  },
  {
    lexeme_id: "ruwikt_pila",
    lemma: "пила",
    stressed_lemma: "пила́",
    pos: "noun",
    gloss_zh: "锯，锯子",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15068518",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 850,
    matched_surface: "пила",
    matched_stressed_surface: "пила́",
    form_label_zh: "主格单数",
    gram_tags_json: '["noun","fem","sg","nom"]'
  },
  {
    lexeme_id: "ruwikt_zamok_lock",
    lemma: "замок",
    stressed_lemma: "замо́к",
    pos: "noun",
    gloss_zh: "锁，门锁",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15063486",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 420,
    matched_surface: "замок",
    matched_stressed_surface: "замо́к",
    form_label_zh: "主格/宾格单数",
    gram_tags_json: '["noun","masc","sg","nom","acc"]'
  },
  {
    lexeme_id: "ruwikt_zamok_castle",
    lemma: "замок",
    stressed_lemma: "за́мок",
    pos: "noun",
    gloss_zh: "城堡，宫殿",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15063486",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 510,
    matched_surface: "замок",
    matched_stressed_surface: "за́мок",
    form_label_zh: "主格/宾格单数",
    gram_tags_json: '["noun","masc","sg","nom","acc"]'
  },
  {
    lexeme_id: "ruwikt_okno",
    lemma: "окно",
    stressed_lemma: "окно́",
    pos: "noun",
    gloss_zh: "窗户，窗口",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=14837304",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 180,
    matched_surface: "окна",
    matched_stressed_surface: "окна́",
    form_label_zh: "属格单数",
    gram_tags_json: '["noun","neut","sg","gen"]'
  },
  {
    lexeme_id: "ruwikt_okno",
    lemma: "окно",
    stressed_lemma: "окно́",
    pos: "noun",
    gloss_zh: "窗户，窗口",
    examples_json: "[]",
    revision_url: "https://ru.wiktionary.org/w/index.php?oldid=14837304",
    license_url: "https://creativecommons.org/licenses/by-sa/4.0/",
    frequency_rank: 180,
    matched_surface: "окна",
    matched_stressed_surface: "о́кна",
    form_label_zh: "主格/宾格复数",
    gram_tags_json: '["noun","neut","pl","nom","acc"]'
  }
];

function makeEnv(overrides = {}) {
  return {
    DAILY_LOOKUP_LIMIT: "100",
    TRANSLATE_ENABLED: "false",
    lookupRows: async (folded) => SAMPLE_ROWS.filter((r) => foldYo(r.matched_surface) === folded),
    ...overrides
  };
}

function postJSON(path, body) {
  return new Request(`https://api.example.invalid${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body)
  });
}

test("lookup strips acute accent and returns Wiktionary source links", async () => {
  const res = await handleRequest(
    postJSON("/v1/lookup", { query: "врачу\u0301", context: "Мне нужно записаться к врачу." }),
    makeEnv()
  );
  assert.equal(res.status, 200);
  const data = await res.json();
  assert.equal(data.entries.length, 1);
  assert.equal(data.entries[0].lemma, "врач");
  assert.equal(data.entries[0].stress, "врачу́");
  assert.equal(data.entries[0].forms[0].label, "与格单数");
  assert.equal(new URL(data.entries[0].source.revisionURL).hostname, "ru.wiktionary.org");
  assert.equal(new URL(data.entries[0].source.licenseURL).hostname, "creativecommons.org");
});

test("disambiguates 'стали' (verb vs noun) while preserving all candidates", async () => {
  const env = makeEnv();
  const verbRes = await handleRequest(
    postJSON("/v1/lookup", { query: "стали", context: "Они стали студентами ИГУ." }),
    env
  );
  const verbData = await verbRes.json();
  assert.equal(verbData.entries.length, 2);
  assert.equal(verbData.entries[0].lemma, "стать");

  const nounRes = await handleRequest(
    postJSON("/v1/lookup", { query: "стали", context: "Эта деталь сделана из прочной стали." }),
    env
  );
  const nounData = await nounRes.json();
  assert.equal(nounData.entries.length, 2);
  assert.equal(nounData.entries[0].lemma, "сталь");
});

test("disambiguates 'пила', 'замок', and 'окна' by context", async () => {
  const env = makeEnv();

  const pilaVerb = await (await handleRequest(
    postJSON("/v1/lookup", { query: "пила", context: "Она пила горячий чай." }),
    env
  )).json();
  assert.equal(pilaVerb.entries[0].lemma, "пить");

  const pilaNoun = await (await handleRequest(
    postJSON("/v1/lookup", { query: "пила", context: "Острая пила лежит в сарае." }),
    env
  )).json();
  assert.equal(pilaNoun.entries[0].lemma, "пила");

  const zamokLock = await (await handleRequest(
    postJSON("/v1/lookup", { query: "замок", context: "Замок сломался, нужен ключ." }),
    env
  )).json();
  assert.equal(zamokLock.entries[0].stress, "замо́к");

  const zamokCastle = await (await handleRequest(
    postJSON("/v1/lookup", { query: "замок", context: "Мы посетили старинный замок." }),
    env
  )).json();
  assert.equal(zamokCastle.entries[0].stress, "за́мок");

  const oknaGenSg = await (await handleRequest(
    postJSON("/v1/lookup", { query: "окна", context: "Стол стоит у окна." }),
    env
  )).json();
  assert.equal(oknaGenSg.entries[0].stress, "окна́");

  const oknaNomPl = await (await handleRequest(
    postJSON("/v1/lookup", { query: "окна", context: "В доме новые окна." }),
    env
  )).json();
  assert.equal(oknaNomPl.entries[0].stress, "о́кна");
});

test("rejects lookups after the daily limit without querying the store", async () => {
  let calls = 0;
  const env = makeEnv({
    DAILY_LOOKUP_LIMIT: "1",
    lookupRows: async () => {
      calls += 1;
      return [];
    }
  });
  const lookup = () => handleRequest(postJSON("/v1/lookup", { query: "врач" }), env);
  assert.equal((await lookup()).status, 200);
  assert.equal((await lookup()).status, 429);
  assert.equal(calls, 1);
});

test("keeps translation disabled by default without calling its provider", async () => {
  const res = await handleRequest(
    postJSON("/v1/translate", { text: "Привет", source: "ru", target: "zh-Hans" }),
    makeEnv({ translateProvider: () => assert.fail("provider must remain disabled") })
  );
  assert.equal(res.status, 429);
});

test("rejects invalid and oversized lookup inputs", async () => {
  const env = makeEnv({ lookupRows: () => assert.fail("invalid input must not reach the store") });
  for (const body of [{ query: 1 }, { query: "\u0301" }, { query: "а".repeat(121) }, { query: "врач", context: 1 }]) {
    assert.equal((await handleRequest(postJSON("/v1/lookup", body), env)).status, 422);
  }
  const oversized = postJSON("/v1/lookup", { query: "а".repeat(5000) });
  assert.equal((await handleRequest(oversized, env)).status, 413);
});
