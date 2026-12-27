import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { buildPatronymic, formatRussianFullName, getDiminutives } from "../src/russian_names.mjs";
import {
  numberToRussianWords,
  formatRussianAmount,
  formatRussianDate,
  normalizeRussianAddress
} from "../src/russian_converters.mjs";
import {
  parseMorphologyTsv,
  buildCaseDrill,
  buildVerbDrill,
  buildStressDrill
} from "../src/drill_engines.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const MORPH_PATH = path.resolve(__dirname, "../../docs/morphology-cases.tsv");

test("Stage 57 Russian patronymics, full names, and diminutives", () => {
  assert.equal(buildPatronymic("Иван", "m"), "Иванович");
  assert.equal(buildPatronymic("Иван", "f"), "Ивановна");
  assert.equal(buildPatronymic("Сергей", "m"), "Сергеевич");
  assert.equal(buildPatronymic("Дмитрий", "f"), "Дмитриевна");
  assert.equal(buildPatronymic("Илья", "m"), "Ильич");
  assert.equal(buildPatronymic("Илья", "f"), "Ильинична");
  assert.equal(buildPatronymic("Пётр", "m"), "Петрович");
  assert.equal(buildPatronymic("Михаил", "f"), "Михайловна");
  assert.equal(
    formatRussianFullName({ lastName: "петров", firstName: "иван", fatherName: "сергей", gender: "m" }),
    "Петров Иван Сергеевич"
  );
  assert.ok(getDiminutives("Александр").includes("Саша"));
});

test("Stage 58 Russian numbers, currency amounts, dates, and addresses", () => {
  assert.equal(numberToRussianWords(0), "ноль");
  assert.equal(numberToRussianWords(1, "f"), "одна");
  assert.equal(numberToRussianWords(2, "f"), "две");
  assert.equal(numberToRussianWords(2143), "две тысячи сто сорок три");
  assert.equal(formatRussianAmount(12501.02, "RUB"), "двенадцать тысяч пятьсот один рубль 02 копейки");
  assert.equal(formatRussianAmount(100, "CNY"), "сто юаней 00 фэней");
  assert.equal(formatRussianDate("2026-12-27"), "27 декабря 2026 г.");
  const addr = normalizeRussianAddress("101000, г Москва, ул Тверская, д 1, кв 5");
  assert.equal(addr.postalCode, "101000");
  assert.equal(addr.normalized, "101000, г. Москва, ул. Тверская, д. 1, кв. 5");
});

test("Stages 49/50/53 drill builders reuse 300 verified morphology cases", () => {
  const entries = parseMorphologyTsv(fs.readFileSync(MORPH_PATH, "utf-8"));
  assert.equal(entries.length, 300);

  const cases = buildCaseDrill(entries, 20);
  const verbs = buildVerbDrill(entries, 20);
  const stresses = buildStressDrill(entries, 20);

  assert.equal(cases.length, 20);
  assert.equal(verbs.length, 20);
  assert.equal(stresses.length, 20);
  assert.ok(stresses.every((s) => s.expectedStress.replace(/\u0301/g, "") === s.promptForm));
});
