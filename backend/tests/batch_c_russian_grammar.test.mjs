import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";

function loadMorphologyRows() {
  const raw = fs.readFileSync(path.resolve("docs/morphology-cases.tsv"), "utf8");
  const lines = raw.trim().split(/\r?\n/);
  const headers = lines[0].split("\t");
  return lines.slice(1).map((line) => {
    const cols = line.split("\t");
    return Object.fromEntries(headers.map((h, i) => [h, cols[i] || ""]));
  });
}

const rows = loadMorphologyRows();

test("C02/C05/C06/C07: morphology-cases.tsv covers 300 rows with strict lemma/stress/analysis integrity", () => {
  assert.equal(rows.length, 300);
  const cyrillicVowelPlusAcute = /(?<![АЕЁИОУЫЭЮЯаеёиоуыэюя])\u0301/;
  for (const r of rows) {
    assert.ok(r.id && r.context && r.form && r.expected_lemma && r.expected_analysis && r.expected_stress);
    assert.equal(cyrillicVowelPlusAcute.test(r.expected_stress), false, `bad stress in row ${r.id}: ${r.expected_stress}`);
  }
});

test("C02: covers noun case paradigms including книга and genitive/oblique forms", () => {
  const kniga = rows.filter((r) => r.expected_lemma === "книга");
  assert.ok(kniga.length >= 2, `expected >= 2 книга cases, got ${kniga.length}`);
  const caseRows = rows.filter((r) => /格|主格|属格|与格|宾格|工具格|前置格|genitive|dative|instrumental|prepositional/i.test(r.expected_analysis));
  assert.ok(caseRows.length >= 20, `expected >= 20 case-analysis rows, got ${caseRows.length}`);
});

test("C05/C06/C07: covers verb aspect pairs, verbs of motion, and conjugation forms", () => {
  const aspectRows = rows.filter((r) => /完成体|未完成体|pf|impf|aspect/i.test(r.expected_analysis));
  assert.ok(aspectRows.length >= 10, `expected >= 10 aspect rows, got ${aspectRows.length}`);
  const motionLemmas = new Set(["идти", "ходить", "ехать", "ездить", "бежать", "бегать", "лететь", "летать", "плыть", "плавать", "нести", "носить"]);
  const motionRows = rows.filter((r) => motionLemmas.has(r.expected_lemma.toLowerCase()));
  assert.ok(motionRows.length >= 5, `expected >= 5 motion verb rows, got ${motionRows.length}`);
  const conjRows = rows.filter((r) => /现在时|第一人称|第二人称|第三人称|变位|1sg|2sg|3sg|3pl|pres/i.test(r.expected_analysis));
  assert.ok(conjRows.length >= 10, `expected >= 10 conjugation rows, got ${conjRows.length}`);
});
