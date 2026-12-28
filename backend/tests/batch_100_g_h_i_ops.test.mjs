import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";

import { BUSINESS_NEGOTIATION_PHRASES, createInterpreterSession } from "../src/dialogue_interpreter_engine.mjs";
import { computeQuoteTotals, scanContractDateConflicts } from "../src/business_quote_engine.mjs";
import { buildPatronymic } from "../src/russian_names.mjs";
import { parseSrtCues, scoreTypingPractice } from "../src/life_tools_engines.mjs";
import { resolveEffectiveTier, verifyDeletionCascadeCoverage } from "../src/entitlement_ops_engine.mjs";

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

test("G01-G04: trade-workbench.json, negotiation phrases, quote math & contract conflict scanner", () => {
  const tw = loadJson("trade-workbench.json");
  assert.ok(tw.terms.length >= 80);
  assert.ok(tw.templates.length >= 20);
  assert.ok(tw.riskRules.length >= 10);
  assert.equal(BUSINESS_NEGOTIATION_PHRASES.length, 5);
  assertValidStressDeep(tw, "trade-workbench.json");

  const totals = computeQuoteTotals([
    { qty: 2, unitPrice: "10.50", currency: "CNY" },
    { qty: 1, unitPrice: "5.25", currency: "CNY" },
  ]);
  assert.equal(totals.totalsByCurrency.CNY, "26.25");

  const conflicts = scanContractDateConflicts([
    "Срок поставки 10 рабочих дней.",
    "Поставка через 10 календарных дней.",
  ]);
  assert.ok(conflicts);
});

test("G05-G08: study-abroad-guide (8 scenarios), campus-life-dictionary (48 entries) & patronymics", () => {
  const guide = loadJson("study-abroad-guide.json");
  const campus = loadJson("campus-life-dictionary.json");
  assert.equal(guide.scenarios.length, 8);
  assert.equal(campus.categories.reduce((acc, c) => acc + c.entries.length, 0), 48);
  assertValidStressDeep(guide, "study-abroad-guide.json");
  assertValidStressDeep(campus, "campus-life-dictionary.json");

  assert.equal(buildPatronymic("Дмитрий", "m"), "Дмитриевич");
  assert.equal(buildPatronymic("Дмитрий", "f"), "Дмитриевна");
  assert.equal(buildPatronymic("Георгий", "m"), "Георгиевич");
  assert.equal(buildPatronymic("Георгий", "f"), "Георгиевна");
});

test("H03-H05/E06: resources-samples integrity, SRT parser, typing scorer & interpreter session", () => {
  const res = loadJson("resources-samples.json");
  assert.equal(res.libraryTexts.length, 8);
  assert.equal(res.videoDialogues.length, 6);
  assert.equal(res.filmWords.length, 18);
  assert.equal(res.podcastEpisodes.length, 6);
  assertValidStressDeep(res, "resources-samples.json");

  const cues = parseSrtCues("1\n00:00:01,000 --> 00:00:03,000\nПривет, мир!\n");
  assert.equal(cues.length, 1);

  const typ = scoreTypingPractice("привет", "привет", 6000);
  assert.equal(typ.accuracyPct, 100);

  const interp = createInterpreterSession();
  assert.equal(interp.addTurn({ sourceText: "你好", translatedText: "Привет" }).ok, true);
});

test("I01/I08: entitlement fail-closed default & deletion cascade completeness check", () => {
  assert.equal(resolveEffectiveTier(undefined).tier, "free");
  assert.equal(verifyDeletionCascadeCoverage(["users", "sessions"], ["users", "sessions"]).complete, true);
  assert.equal(verifyDeletionCascadeCoverage(["users", "sessions", "sync_state"], ["users", "sessions"]).complete, false);
});
