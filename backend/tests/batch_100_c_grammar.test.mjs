import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";

import {
  RUSSIAN_ALPHABET_33,
  classifyRussianLetter,
  selectNumeralNounForm,
  disambiguateHomograph,
} from "../src/russian_basics_engine.mjs";
import {
  numberToRussianWords,
  formatRussianAmount,
  formatRussianDate,
  normalizeRussianAddress,
} from "../src/russian_converters.mjs";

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

test("C01: russian-alphabet.json has all 33 Cyrillic letters with valid stress & classifier match", () => {
  const alpha = loadJson("russian-alphabet.json");
  assert.equal(alpha.letters.length, 33);
  assert.equal(RUSSIAN_ALPHABET_33.length, 33);
  assertValidStressDeep(alpha, "russian-alphabet.json");
  const kinds = RUSSIAN_ALPHABET_33.map((ch) => classifyRussianLetter(ch));
  assert.ok(kinds.filter((k) => k === "vowel").length === 10);
  assert.ok(kinds.filter((k) => k === "sign").length === 2);
});

test("C02/C03/C05/C06/C07: morphology-course.json has 18 paradigms & 315 questions (all 300 TSV mapped) with valid stress", () => {
  const morph = loadJson("morphology-course.json");
  assert.equal(morph.paradigms.length, 18);
  assert.equal(morph.questions.length, 315);
  assert.equal(new Set(morph.questions.map((q) => q.sourceCaseID).filter(Boolean)).size, 300);
  assertValidStressDeep(morph, "morphology-course.json");
});

test("C03/C04/C05/C06/C07: grammar.json has 17 unique lessons with valid stress", () => {
  const gram = loadJson("grammar.json");
  assert.equal(gram.lessons.length, 17);
  assert.equal(new Set(gram.lessons.map((l) => l.id)).size, 17);
  assertValidStressDeep(gram, "grammar.json");
});

test("C04: numeral agreement handles 1/2-4/5+/11-14 teen override and converters", () => {
  assert.equal(selectNumeralNounForm(1, ["книга", "книги", "книг"]), "книга");
  assert.equal(selectNumeralNounForm(2, ["книга", "книги", "книг"]), "книги");
  assert.equal(selectNumeralNounForm(11, ["книга", "книги", "книг"]), "книг");
  assert.equal(selectNumeralNounForm(12, ["книга", "книги", "книг"]), "книг");
  assert.equal(selectNumeralNounForm(14, ["книга", "книги", "книг"]), "книг");
  assert.equal(selectNumeralNounForm(21, ["книга", "книги", "книг"]), "книга");

  assert.ok(numberToRussianWords(25).includes("двадцать"));
  assert.ok(formatRussianAmount(100, "RUB").length > 0);
  assert.ok(formatRussianDate("2026-12-28").length > 0);
  assert.ok(normalizeRussianAddress("г. Москва, ул. Тверская, д. 1").normalized.includes("Москва"));
});

test("D01: homograph disambiguator covers замок, мука, плачу, стали", () => {
  for (const w of ["замок", "мука", "плачу", "стали"]) {
    const res = disambiguateHomograph(w, "");
    assert.ok(res, `missing result for ${w}`);
  }
});
