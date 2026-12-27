import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import {
  scoreTypingPractice,
  parseSrtCues,
  alignBilingualSubtitles,
} from "../src/life_tools_engines.mjs";

const CYRILLIC_VOWELS = new Set([..."аеёиоуыэюяАЕЁИОУЫЭЮЯ"]);

function assertStressMarksValid(rawText, label) {
  for (let i = 0; i < rawText.length; i++) {
    if (rawText[i] === "\u0301") {
      const prev = rawText[i - 1];
      assert.ok(CYRILLIC_VOWELS.has(prev), `Invalid U+0301 after '${prev}' in ${label}`);
    }
  }
}

test("Stage 56 study-abroad-guide.json has 8 scenarios and valid U+0301 stress marks", () => {
  const filePath = path.resolve(process.cwd(), "backend/data/study-abroad-guide.json");
  const raw = fs.readFileSync(filePath, "utf8");
  assertStressMarksValid(raw, "study-abroad-guide.json");
  const data = JSON.parse(raw);
  assert.equal(data.scenarios.length, 8);
  const ids = new Set();
  for (const sc of data.scenarios) {
    assert.ok(!ids.has(sc.id));
    ids.add(sc.id);
    assert.ok(sc.checklist.length >= 2);
    assert.ok(sc.phrases.length >= 2);
  }
});

test("Stage 65 campus-life-dictionary.json has 48 unique entries across 4 life categories", () => {
  const filePath = path.resolve(process.cwd(), "backend/data/campus-life-dictionary.json");
  const raw = fs.readFileSync(filePath, "utf8");
  assertStressMarksValid(raw, "campus-life-dictionary.json");
  const data = JSON.parse(raw);
  assert.equal(data.categories.length, 4);
  const ids = new Set();
  let total = 0;
  for (const cat of data.categories) {
    assert.equal(cat.entries.length, 12);
    for (const e of cat.entries) {
      assert.ok(!ids.has(e.id), `duplicate id ${e.id}`);
      ids.add(e.id);
      total++;
    }
  }
  assert.equal(total, 48);
});

test("Stage 59 scoreTypingPractice computes accuracy, WPM, CPM, and ё/е mismatch", () => {
  const perfect = scoreTypingPractice("Приве́т, мир!", "Привет, мир!", 30_000);
  assert.equal(perfect.accuracyPct, 100);
  assert.equal(perfect.completed, true);
  assert.ok(perfect.cpm > 0);
  assert.ok(perfect.wpm > 0);

  const yoErr = scoreTypingPractice("Всё хорошо", "Все хорошо", 60_000);
  assert.equal(yoErr.completed, false);
  assert.equal(yoErr.yoSoftMismatches, 1);
  assert.equal(yoErr.errors[0].kind, "yo_vs_e");
});

test("Stage 63 parseSrtCues and alignBilingualSubtitles match timestamps locally", () => {
  const ruSrt = `1
00:00:01,000 --> 00:00:03,000
Доброе утро!

2
00:00:05,000 --> 00:00:08,000
Как ваши дела?`;

  const zhSrt = `1
00:00:01,200 --> 00:00:03,100
早上好！

2
00:00:05,100 --> 00:00:07,900
您最近好吗？`;

  const cues = parseSrtCues(ruSrt);
  assert.equal(cues.length, 2);
  const aligned = alignBilingualSubtitles(ruSrt, zhSrt, 500);
  assert.equal(aligned.length, 2);
  assert.equal(aligned[0].ruText, "Доброе утро!");
  assert.equal(aligned[0].zhText, "早上好！");
  assert.equal(aligned[1].zhText, "您最近好吗？");
});
