import test from "node:test";
import assert from "node:assert/strict";

import {
  removeLastGrapheme,
  analyzeYoStress,
  cleanSearchQuery,
  normalizeSearchKey,
  detectSearchDirection,
  getAccentContrastQuiz,
  searchLexiconEntries,
} from "../src/lexicon_search_engine.mjs";

test("C08-02: removeLastGrapheme removes full accented letter without leaving orphan U+0301", () => {
  const after = removeLastGrapheme("рука́");
  assert.equal(after, "рук");
  assert.equal(after.includes("\u0301"), false);
  assert.equal(removeLastGrapheme("а́"), "");
  assert.equal(removeLastGrapheme(""), "");
});

test("C08-07/08: ё stress hint and за́мок vs замо́к contrast quiz", () => {
  const yo = analyzeYoStress("ёлка");
  assert.equal(yo.hasYo, true);
  assert.equal(yo.display, "ёлка");
  assert.ok(yo.hint.includes("重音"));
  assert.equal(analyzeYoStress("книга").hasYo, false);

  const quiz = getAccentContrastQuiz();
  assert.equal(quiz.length, 2);
  assert.equal(quiz[0].answer, "за́мок");
  assert.equal(quiz[1].answer, "замо́к");
});

test("C08-12 & D06-03/04: query cleaning, direction detection, and accent-insensitive search preserving display", () => {
  assert.equal(cleanSearchQuery("   добрый    день   "), "добрый день");
  assert.equal(normalizeSearchKey("За́мок  и  ёлка"), "замок и елка");
  assert.equal(detectSearchDirection("книга"), "ru-zh");
  assert.equal(detectSearchDirection("书籍"), "zh-ru");
  assert.equal(detectSearchDirection("книга", "zh-ru"), "zh-ru");

  const entries = [
    { id: "1", ru: "за́мок", zh: "城堡" },
    { id: "2", ru: "замо́к", zh: "锁" },
    { id: "3", ru: "ёлка", zh: "冷杉；新年树" },
  ];
  const res = searchLexiconEntries(entries, "замок");
  assert.equal(res.total, 2);
  assert.equal(res.results[0].displayRu, "за́мок");
  assert.equal(res.results[1].displayRu, "замо́к");

  const yoRes = searchLexiconEntries(entries, "елка");
  assert.equal(yoRes.total, 1);
  assert.equal(yoRes.results[0].displayRu, "ёлка");

  assert.equal(searchLexiconEntries(entries, "   ").total, 0);
  assert.equal(searchLexiconEntries(entries, "a".repeat(200)).total, 0);
});
