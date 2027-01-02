import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";

import { buildVocabMatchRound, scoreVocabGameSession, buildWeeklyStudyReport } from "../src/game_and_report_engine.mjs";
import { analyzeRussianSentence, reviewRussianEssay } from "../src/learning_assist_engines.mjs";

const loadJson = (fn) => JSON.parse(fs.readFileSync(path.resolve("backend/data", fn), "utf8"));
const BAD_STRESS = /(?<![АЕЁИОУЫЭЮЯаеёиоуыэюя])\u0301/;

function assertValidStressDeep(val, label) {
  if (typeof val === "string") {
    assert.equal(BAD_STRESS.test(val), false, `bad U+0301 stress in ${label}: ${val}`);
  } else if (Array.isArray(val)) {
    val.forEach((v, i) => assertValidStressDeep(v, `${label}[${i}]`));
  } else if (val && typeof val === "object") {
    for (const [k, v] of Object.entries(val)) assertValidStressDeep(v, `${label}.${k}`);
  }
}

test("D02/F05: complex sentence analyzer & essay reviewer handle Russian clauses cleanly", () => {
  const sent = analyzeRussianSentence("Я знаю, что она учится в университете, потому что любит историю.");
  assert.ok(sent.clauses.length >= 2);
  const rev = reviewRussianEssay("Я хорошо говорю по-русски и люблю читать книги.");
  assert.ok(rev && Array.isArray(rev.issues));
});

test("E03/E07: wordbooks.json has 5 books and feeds unique vocab matching game rounds", () => {
  const wb = loadJson("wordbooks.json");
  assert.equal(wb.books.length, 5);
  assertValidStressDeep(wb, "wordbooks.json");
  const sampleWords = (wb.books[0].words || []).slice(0, 8).map((w) => ({
    id: w.id,
    ru: w.stressed || w.lemma,
    zh: w.meaningZh,
  }));
  const round = buildVocabMatchRound(sampleWords, { pairCount: 5 });
  assert.equal(round.selectedCount, 5);
  const scored = scoreVocabGameSession(round.pairs.map((p) => ({ id: p.id, isCorrect: true })));
  assert.equal(scored.accuracy, 100);
});

test("E08/F02/F03: listening & speaking courses have 6 dialogues/scenarios each with valid stress", () => {
  const listen = loadJson("listening-course.json");
  const speak = loadJson("speaking-course.json");
  const scen = loadJson("speaking-scenarios.json");
  assert.equal(listen.dialogues.length, 6);
  assert.equal(speak.scenarios.length, 6);
  assert.equal(scen.scenarios.length, 6);
  assertValidStressDeep(listen, "listening-course.json");
  assertValidStressDeep(speak, "speaking-course.json");
  assertValidStressDeep(scen, "speaking-scenarios.json");
});

test("F04/F06/F07: reading articles (9+6), exams-course (144 questions) & trki pack (12 items) pass integrity", () => {
  const read = loadJson("reading-articles.json");
  const graded = loadJson("graded-reading-pack.json");
  const exams = loadJson("exams-course.json");
  const trki = loadJson("trki-practice-pack.json");
  assert.equal(read.articles.length, 9);
  assert.equal(graded.articles.length, 6);
  assert.equal(exams.questions.length, 144);
  assert.equal(new Set(exams.questions.map((q) => q.id)).size, 144);
  assert.equal(trki.items.length, 12);
  assertValidStressDeep(exams, "exams-course.json");
  assertValidStressDeep(trki, "trki-practice-pack.json");
});

test("F08: weekly report aggregates zero-day logs safely without NaN", () => {
  const r = buildWeeklyStudyReport([]);
  assert.equal(r.weightedAccuracy, 0);
  assert.equal(r.activeDays, 0);
  assert.equal(r.bestStreak, 0);
});
