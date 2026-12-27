import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import {
  reviewRussianEssay,
  analyzeRussianSentence,
  startScenario,
  evaluateScenarioTurn,
} from "../src/learning_assist_engines.mjs";

const scenariosPath = path.resolve(process.cwd(), "backend/data/speaking-scenarios.json");
const scenariosData = JSON.parse(fs.readFileSync(scenariosPath, "utf8"));
const CYRILLIC_VOWELS = new Set([..."аеёиоуыэюяАЕЁИОУЫЭЮЯ"]);

test("Stage 52 speaking-scenarios.json has valid structure, links, and U+0301 stress marks", () => {
  assert.ok(Array.isArray(scenariosData.scenarios));
  assert.ok(scenariosData.scenarios.length >= 6);

  const ids = new Set();
  for (const sc of scenariosData.scenarios) {
    assert.ok(!ids.has(sc.id), `duplicate scenario id: ${sc.id}`);
    ids.add(sc.id);
    const turnIds = new Set(sc.turns.map((t) => t.id));
    for (const t of sc.turns) {
      assert.ok(t.options.length >= 1);
      for (const o of t.options) {
        if (o.nextTurnId !== null) {
          assert.ok(turnIds.has(o.nextTurnId), `broken nextTurnId ${o.nextTurnId} in ${sc.id}`);
        }
      }
    }
  }

  const raw = fs.readFileSync(scenariosPath, "utf8");
  for (let i = 0; i < raw.length; i++) {
    if (raw[i] === "\u0301") {
      const prev = raw[i - 1];
      assert.ok(CYRILLIC_VOWELS.has(prev), `U+0301 after non-vowel '${prev}' in speaking-scenarios.json`);
    }
  }
});

test("Stage 47 reviewRussianEssay catches orthography, mixed script, duplicates, and missing commas", () => {
  const clean = reviewRussianEssay("Я изучаю русский язык, потому что он очень интересный.");
  assert.equal(clean.issues.length, 0);
  assert.equal(clean.score, 100);

  const noisy = reviewRussianEssay("Мы жывём в городе я я хочу учиться потому что это важно, но нужно читать чюдесные книги в пaрке.");
  const ruleIds = new Set(noisy.issues.map((i) => i.ruleId));
  assert.ok(ruleIds.has("ortho_zhi_shi"));
  assert.ok(ruleIds.has("ortho_chu_schu"));
  assert.ok(ruleIds.has("duplicate_word"));
  assert.ok(ruleIds.has("punct_potomu_chto"));
  assert.ok(ruleIds.has("mixed_latin_cyrillic"));
  assert.ok(noisy.score < 60);
});

test("Stage 48 analyzeRussianSentence decomposes complex clauses and maps preposition cases", () => {
  const simple = analyzeRussianSentence("Мы работаем в офисе.");
  assert.equal(simple.complexity, "simple");
  assert.equal(simple.clauseCount, 1);
  assert.equal(simple.prepositions[0].preposition, "в");

  const complex = analyzeRussianSentence(
    "Я читаю книгу, которую купил в магазине, потому что она помогает в учёбе."
  );
  assert.equal(complex.complexity, "complex");
  assert.equal(complex.clauseCount, 3);
  assert.equal(complex.clauses[0].type, "main");
  assert.equal(complex.clauses[1].type, "relative");
  assert.equal(complex.clauses[2].type, "causal");
  assert.ok(complex.prepositions.some((p) => p.preposition === "в" && p.objectToken === "магазине"));
});

test("Stage 52 speaking scenario state machine runs end-to-end and rejects unmatched input", () => {
  const s0 = startScenario(scenariosData, "cafe_order");
  assert.equal(s0.turnId, "t1");
  assert.equal(s0.completed, false);

  const bad = evaluateScenarioTurn(scenariosData, "cafe_order", "t1", { userText: "привет" });
  assert.equal(bad.accepted, false);
  assert.ok(bad.suggestedSampleRu.length > 0);

  const step1 = evaluateScenarioTurn(scenariosData, "cafe_order", "t1", { userText: "один капучино пожалуйста" });
  assert.equal(step1.accepted, true);
  assert.equal(step1.nextTurn.turnId, "t2");

  const step2 = evaluateScenarioTurn(scenariosData, "cafe_order", "t2", { optionId: "o2b" });
  assert.equal(step2.accepted, true);
  assert.equal(step2.nextTurn.turnId, "t3");

  const step3 = evaluateScenarioTurn(scenariosData, "cafe_order", "t3", { userText: "картой спасибо" });
  assert.equal(step3.accepted, true);
  assert.equal(step3.completed, true);
});
