import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { evaluatePlacementDiagnostic, estimateCefrLevel } from "../src/diagnostic_engine.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PACK_PATH = path.resolve(__dirname, "../data/placement-diagnostic.json");
const pack = JSON.parse(fs.readFileSync(PACK_PATH, "utf-8"));

const CYR_VOWELS = new Set("аеёиоуыэюяАЕЁИОУЫЭЮЯ".split(""));
const ACUTE = "\u0301";

test("Stage 46 placement-diagnostic.json has 20 valid questions and valid U+0301 stress marks", () => {
  assert.equal(pack.module, "stage46_placement_diagnostic");
  assert.equal(pack.domains.length, 5);
  assert.equal(pack.questions.length, 20);
  const raw = fs.readFileSync(PACK_PATH, "utf-8");
  for (let i = 0; i < raw.length; i++) {
    if (raw[i] === ACUTE) {
      assert.ok(i > 0 && CYR_VOWELS.has(raw[i - 1]), `Invalid U+0301 at ${i}`);
    }
  }
});

test("Stage 46 empty or invalid answers evaluate safely to A0 with full review plan", () => {
  const res = evaluatePlacementDiagnostic({}, pack);
  assert.equal(res.level, "A0");
  assert.equal(res.answeredCount, 0);
  assert.equal(res.totalCorrect, 0);
  assert.equal(res.wrongItems.length, 20);
  assert.equal(res.recommendedPlan.length, 3);

  const invalid = evaluatePlacementDiagnostic({ q01: 99, q02: -1, q03: "bad" }, pack);
  assert.equal(invalid.answeredCount, 0);
  assert.equal(invalid.totalCorrect, 0);
});

test("Stage 46 all-correct answers evaluate to B2 and prioritize consistently", () => {
  const answers = {};
  for (const q of pack.questions) answers[q.id] = q.correctIndex;
  const res = evaluatePlacementDiagnostic(answers, pack);
  assert.equal(res.level, "B2");
  assert.equal(res.totalCorrect, 20);
  assert.equal(res.weightedRatio, 1);
  assert.equal(res.wrongItems.length, 0);
});

test("Stage 46 partial answers pinpoint weakest domain accurately", () => {
  const answers = {};
  for (const q of pack.questions) {
    // Miss all trade questions, ace everything else
    answers[q.id] = q.domain === "trade" ? (q.correctIndex + 1) % q.options.length : q.correctIndex;
  }
  const res = evaluatePlacementDiagnostic(answers, pack);
  assert.equal(res.weakestDomain, "trade");
  assert.equal(res.recommendedPlan[0].targetModule, "trade_workbench");
  assert.equal(res.recommendedPlan[0].dailyMinutes, 15);
  assert.equal(res.wrongItems.length, 4);
  assert.equal(estimateCefrLevel(res.weightedRatio), res.level);
});
