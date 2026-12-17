import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { handleRequest } from "../src/worker.mjs";
import { foldYo } from "../src/disambiguator.mjs";

const SAMPLE_ROWS = [
  { lexeme_id: "ruwikt_vrach", lemma: "врач", stressed_lemma: "врач", pos: "noun", gloss_zh: "医生，医师", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15073406", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 120, matched_surface: "врачу", matched_stressed_surface: "врачу́", form_label_zh: "与格单数", gram_tags_json: '["noun","masc","sg","dat"]' },
  { lexeme_id: "ruwikt_stat", lemma: "стать", stressed_lemma: "стать", pos: "verb", gloss_zh: "成为，变成", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=14976962", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 150, matched_surface: "стали", matched_stressed_surface: "ста́ли", form_label_zh: "过去时复数", gram_tags_json: '["verb","pfv","past","pl"]' },
  { lexeme_id: "ruwikt_stal", lemma: "сталь", stressed_lemma: "сталь", pos: "noun", gloss_zh: "钢，钢铁", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=14976447", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 600, matched_surface: "стали", matched_stressed_surface: "ста́ли", form_label_zh: "属格单数", gram_tags_json: '["noun","fem","sg","gen","dat","pre"]' },
  { lexeme_id: "ruwikt_pit", lemma: "пить", stressed_lemma: "пить", pos: "verb", gloss_zh: "喝，饮", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15084377", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 210, matched_surface: "пила", matched_stressed_surface: "пила́", form_label_zh: "过去时阴性单数", gram_tags_json: '["verb","impf","past","fem","sg"]' },
  { lexeme_id: "ruwikt_pila", lemma: "пила", stressed_lemma: "пила́", pos: "noun", gloss_zh: "锯，锯子", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15068518", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 850, matched_surface: "пила", matched_stressed_surface: "пила́", form_label_zh: "主格单数", gram_tags_json: '["noun","fem","sg","nom"]' },
  { lexeme_id: "ruwikt_zamok_lock", lemma: "замок", stressed_lemma: "замо́к", pos: "noun", gloss_zh: "锁，门锁", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15063486", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 420, matched_surface: "замок", matched_stressed_surface: "замо́к", form_label_zh: "主格单数", gram_tags_json: '["noun","masc","sg","nom","acc"]' },
  { lexeme_id: "ruwikt_zamok_castle", lemma: "замок", stressed_lemma: "за́мок", pos: "noun", gloss_zh: "城堡，宫殿", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15063486", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 510, matched_surface: "замок", matched_stressed_surface: "за́мок", form_label_zh: "宾格单数", gram_tags_json: '["noun","masc","sg","nom","acc"]' },
  { lexeme_id: "ruwikt_okno", lemma: "окно", stressed_lemma: "окно́", pos: "noun", gloss_zh: "窗户，窗口", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=14837304", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 180, matched_surface: "окна", matched_stressed_surface: "окна́", form_label_zh: "属格单数", gram_tags_json: '["noun","neut","sg","gen"]' },
  { lexeme_id: "ruwikt_okno", lemma: "окно", stressed_lemma: "окно́", pos: "noun", gloss_zh: "窗户，窗口", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=14837304", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 180, matched_surface: "окна", matched_stressed_surface: "о́кна", form_label_zh: "主格复数", gram_tags_json: '["noun","neut","pl","nom","acc"]' },
  { lexeme_id: "ruwikt_idti", lemma: "идти", stressed_lemma: "идти́", pos: "verb", gloss_zh: "走，行进", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15067987", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 75, matched_surface: "шла", matched_stressed_surface: "шла́", form_label_zh: "过去时阴性单数", gram_tags_json: '["verb","impf","past","fem","sg"]' },
  { lexeme_id: "ruwikt_chelovek", lemma: "человек", stressed_lemma: "челове́к", pos: "noun", gloss_zh: "人，人类", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15026936", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 50, matched_surface: "людей", matched_stressed_surface: "люде́й", form_label_zh: "属格复数", gram_tags_json: '["noun","masc","pl","gen","acc"]' },
  { lexeme_id: "ruwikt_yolka", lemma: "ёлка", stressed_lemma: "ёлка", pos: "noun", gloss_zh: "云杉；新年枞树", examples_json: "[]", revision_url: "https://ru.wiktionary.org/w/index.php?oldid=15043625", license_url: "https://creativecommons.org/licenses/by-sa/4.0/", frequency_rank: 460, matched_surface: "ёлками", matched_stressed_surface: "ёлками", form_label_zh: "工具格复数", gram_tags_json: '["noun","fem","pl","ins"]' }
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
  assert.equal(data.entries[0].lemma, "врач");
  assert.equal(data.entries[0].stress, "врачу́");
  assert.equal(data.entries[0].forms[0].label, "与格单数");
  assert.equal(new URL(data.entries[0].source.revisionURL).hostname, "ru.wiktionary.org");
  assert.equal(new URL(data.entries[0].source.licenseURL).hostname, "creativecommons.org");
});

test("disambiguates 'стали' (verb vs noun) while preserving all candidates", async () => {
  const env = makeEnv();
  const verbData = await (await handleRequest(
    postJSON("/v1/lookup", { query: "стали", context: "Мы стали друзьями." }),
    env
  )).json();
  assert.equal(verbData.entries.length, 2);
  assert.equal(verbData.entries[0].lemma, "стать");

  const nounData = await (await handleRequest(
    postJSON("/v1/lookup", { query: "стали", context: "Нож сделан из стали." }),
    env
  )).json();
  assert.equal(nounData.entries.length, 2);
  assert.equal(nounData.entries[0].lemma, "сталь");
});

test("disambiguates 'пила', 'замок', and 'окна' across TSV sentences", async () => {
  const env = makeEnv();

  const pilaVerb = await (await handleRequest(
    postJSON("/v1/lookup", { query: "пила", context: "Она пила воду." }),
    env
  )).json();
  assert.equal(pilaVerb.entries[0].lemma, "пить");

  const pilaNoun = await (await handleRequest(
    postJSON("/v1/lookup", { query: "пила", context: "На столе лежит пила." }),
    env
  )).json();
  assert.equal(pilaNoun.entries[0].lemma, "пила");

  const zamokCastle = await (await handleRequest(
    postJSON("/v1/lookup", { query: "замок", context: "Мы увидели старый замок на горе." }),
    env
  )).json();
  assert.equal(zamokCastle.entries[0].stress, "за́мок");

  const zamokLock = await (await handleRequest(
    postJSON("/v1/lookup", { query: "замок", context: "На двери сломался замок." }),
    env
  )).json();
  assert.equal(zamokLock.entries[0].stress, "замо́к");

  const oknaNomPl = await (await handleRequest(
    postJSON("/v1/lookup", { query: "окна", context: "Все окна открыты." }),
    env
  )).json();
  assert.equal(oknaNomPl.entries[0].stress, "о́кна");

  const oknaGenSg = await (await handleRequest(
    postJSON("/v1/lookup", { query: "окна", context: "У окна стоит стол." }),
    env
  )).json();
  assert.equal(oknaGenSg.entries[0].stress, "окна́");
});

test("resolves suppletive forms 'шла', 'людей', and yo-word 'ёлками'", async () => {
  const env = makeEnv();
  const shla = await (await handleRequest(postJSON("/v1/lookup", { query: "шла", context: "Она шла домой." }), env)).json();
  assert.equal(shla.entries[0].lemma, "идти");

  const lyudey = await (await handleRequest(postJSON("/v1/lookup", { query: "людей", context: "Людей ещё не было." }), env)).json();
  assert.equal(lyudey.entries[0].lemma, "человек");

  const yolkami = await (await handleRequest(postJSON("/v1/lookup", { query: "ёлками", context: "Под ёлками лежал снег." }), env)).json();
  assert.equal(yolkami.entries[0].lemma, "ёлка");
  assert.equal(yolkami.entries[0].stress, "ёлками");
});

test("enforces hard daily quota circuit breaker and keeps translate closed until verified", async () => {
  const env = makeEnv({ DAILY_LOOKUP_LIMIT: "1" });
  const first = await handleRequest(postJSON("/v1/lookup", { query: "врач" }), env);
  assert.equal(first.status, 200);

  const second = await handleRequest(postJSON("/v1/lookup", { query: "врач" }), env);
  assert.equal(second.status, 429);

  const translateBlocked = await handleRequest(
    postJSON("/v1/translate", { text: "Привет", source: "ru", target: "zh-Hans" }),
    env
  );
  assert.equal(translateBlocked.status, 429);
});

test("routes enabled translation to Workers AI m2m100-1.2b and enforces daily limit", async (t) => {
  const quotaStore = createQuotaStore(t);
  let aiCalls = 0;
  const env = makeEnv({
    TRANSLATE_ENABLED: "true",
    DAILY_TRANSLATE_LIMIT: "1",
    AI: {
      run: async (model, input) => {
        aiCalls += 1;
        assert.equal(model, "@cf/meta/m2m100-1.2b");
        assert.equal(input.source_lang, "ru");
        assert.equal(input.target_lang, "zh");
        return { translated_text: "你好" };
      }
    }
  });
  const unboundRes = await handleRequest(
    postJSON("/v1/translate", { text: "Привет", source: "ru", target: "zh-Hans" }),
    env
  );
  assert.equal(unboundRes.status, 503);
  assert.equal(aiCalls, 0);

  const okRes = await handleRequest(
    postJSON("/v1/translate", { text: "Привет", source: "ru", target: "zh-Hans" }),
    { ...env, DB: quotaStore }
  );
  assert.equal(okRes.status, 200);
  assert.equal((await okRes.json()).translation, "你好");
  assert.equal(aiCalls, 1);

  const blockedRes = await handleRequest(
    postJSON("/v1/translate", { text: "Спасибо", source: "ru", target: "zh-Hans" }),
    { ...env, DB: quotaStore }
  );
  assert.equal(blockedRes.status, 429);
  assert.equal(aiCalls, 1);
});

function createQuotaStore(t) {
  const db = new DatabaseSync(":memory:");
  t.after(() => db.close());
  db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  return {
    prepare(sql) {
      const statement = db.prepare(sql);
      return {
        bind(...values) {
          const params = Object.fromEntries(values.map((value, index) => ["?" + (index + 1), value]));
          return { run: () => ({ meta: { changes: statement.run(params).changes } }) };
        }
      };
    }
  };
}

test("caps concurrent requests across instances sharing SQLite", async (t) => {
  const DB = createQuotaStore(t);
  let calls = 0;
  const AI = { async run() { calls++; return { translated_text: "Привет" }; } };
  const responses = await Promise.all(Array.from({ length: 301 }, () => handleRequest(
    postJSON("/v1/translate", { text: "你好", source: "zh-Hans", target: "ru" }),
    { DB, AI, TRANSLATE_ENABLED: "true", DAILY_TRANSLATE_LIMIT: "9999" }
  )));
  assert.equal(calls, 300);
  assert.equal(responses.filter(r => r.status === 200).length, 300);
  assert.equal(responses.filter(r => r.status === 429).length, 1);
});

test("quota storage failure prevents AI calls and hides database errors", async () => {
  let calls = 0;
  const res = await handleRequest(
    postJSON("/v1/translate", { text: "你好", source: "zh-Hans", target: "ru" }),
    {
      TRANSLATE_ENABLED: "true",
      DB: { prepare() { throw new Error("database details"); } },
      AI: { async run() { calls++; } }
    }
  );
  assert.equal(calls, 0);
  assert.equal(res.status, 503);
  assert.deepEqual(await res.json(), { error: "quota_store_unavailable" });
});

test("alphabet serves the complete course without database or AI bindings", async () => {
  const response = await handleRequest(postJSON("/v1/alphabet", {}), {});
  assert.equal(response.status, 200);
  const {version, language, letters} = await response.json();
  assert.equal(version, 1);
  assert.equal(language, "ru");
  assert.equal(letters.map(letter => letter.uppercase).join(""), "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ");
  assert.equal(new Set(letters.map(letter => letter.id)).size, 33);
  assert.ok(letters.every((letter, index) => letter.order === index + 1 && letter.examples.length >= 3));
});

test("wordbooks exposes five A1-A2 courses (100 unique words) without DB or inference", async () => {
  const response = await handleRequest(postJSON("/v1/wordbooks", {}), {});
  assert.equal(response.status, 200);
  const { version, language, books } = await response.json();
  assert.equal(version, 1);
  assert.equal(language, "ru");
  assert.deepEqual(books.map(b => b.id).sort(), ["campus", "daily", "health", "shopping", "travel"]);
  assert.ok(books.every(b => ["A1", "A2"].includes(b.level) && b.words.length === 20));
  assert.equal(new Set(books.flatMap(b => b.words.map(w => w.id))).size, 100);
});

test("grammar serves seventeen bilingual lessons without DB or inference", async () => {
  const response = await handleRequest(postJSON("/v1/grammar", {}), {});
  assert.equal(response.status, 200);
  const {version, language, lessons} = await response.json();
  assert.equal(version, 1);
  assert.equal(language, "ru");
  assert.equal(lessons[0].id, "noun-gender");
  assert.equal(lessons.length, 17);
  assert.equal(new Set(lessons.map(l => l.id)).size, 17);
  assert.ok(lessons.every(l => l.examples.length === 3 && l.questions.length === 4));
  const questions = lessons.flatMap(l => l.questions);
  assert.equal(new Set(questions.map(q => q.id)).size, 68);
  assert.ok(questions.every(q => q.options.length === 3 && new Set(q.options).size === 3 &&
    Number.isInteger(q.answerIndex) && q.options[q.answerIndex] && q.whyRu && q.whyZh));
});
