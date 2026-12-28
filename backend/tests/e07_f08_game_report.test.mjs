import test from "node:test";
import assert from "node:assert/strict";

import {
  buildVocabMatchRound,
  scoreVocabGameSession,
  buildWeeklyStudyReport,
} from "../src/game_and_report_engine.mjs";

test("E07: vocab match round deduplicates IDs/glosses and scores streaks + missed IDs", () => {
  const words = [
    { id: "w1", ru: "кни́га", zh: "书" },
    { id: "w1", ru: "кни́га", zh: "书" },
    { id: "w2", ru: "том", zh: "书" }, // duplicate gloss
    { id: "w3", ru: "стол", zh: "桌子" },
    { id: "w4", ru: "окно́", zh: "窗户" },
  ];
  const round = buildVocabMatchRound(words, { pairCount: 4 });
  assert.equal(round.selectedCount, 3);
  assert.equal(round.shortfall, 1);

  const score = scoreVocabGameSession([
    { id: "w1", isCorrect: true },
    { id: "w3", isCorrect: true },
    { id: "w4", isCorrect: false },
    { id: "w4", isCorrect: false },
  ]);
  assert.equal(score.total, 4);
  assert.equal(score.correct, 2);
  assert.equal(score.accuracy, 50);
  assert.equal(score.maxStreak, 2);
  assert.deepEqual(score.missedIds, ["w4"]);
});

test("F08: weekly study report computes weighted accuracy, streaks & weak domains", () => {
  const report = buildWeeklyStudyReport([
    { date: "2026-12-21", minutes: 20, reviews: 10, newWords: 5, attempts: 10, correct: 10, errorsByDomain: {} },
    { date: "2026-12-22", minutes: 0, reviews: 0, newWords: 0, attempts: 0, correct: 0 },
    { date: "2026-12-23", minutes: 30, reviews: 20, newWords: 8, attempts: 90, correct: 45, errorsByDomain: { case: 12, verb: 5 } },
    { date: "2026-12-24", minutes: 15, reviews: 10, newWords: 3, attempts: 0, correct: 0, errorsByDomain: { case: 3 } },
  ]);
  assert.equal(report.dayCount, 4);
  assert.equal(report.activeDays, 3);
  assert.equal(report.totalMinutes, 65);
  assert.equal(report.totalReviews, 40);
  assert.equal(report.totalNewWords, 16);
  // Weighted: (10 + 45) / (10 + 90) = 55.0%, NOT naive avg (100% + 50%) / 2 = 75%
  assert.equal(report.weightedAccuracy, 55);
  assert.equal(report.bestStreak, 2);
  assert.equal(report.weakDomains[0].domain, "case");
  assert.equal(report.weakDomains[0].errorCount, 15);
});
