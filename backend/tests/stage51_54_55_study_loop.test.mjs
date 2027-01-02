import test from "node:test";
import assert from "node:assert/strict";
import {
  gradeDictation,
  analyzeMistakes,
  scheduleNextReview,
  buildDailyStudyReport,
} from "../src/study_loop_engines.mjs";

test("Stage 51 gradeDictation handles exact match, ё/е warnings, and word diffs", () => {
  const exact = gradeDictation("До́брое у́тро, мир!", "доброе утро мир");
  assert.equal(exact.exactMatch, true);
  assert.equal(exact.accuracyPct, 100);
  assert.equal(exact.yoWarnings, 0);

  const yo = gradeDictation("Он пришёл домой", "Он пришел домой");
  assert.equal(yo.exactMatch, false);
  assert.equal(yo.yoFoldedMatch, true);
  assert.equal(yo.yoWarnings, 1);
  assert.ok(yo.wordDiff.some((d) => d.op === "yo_mismatch" && d.expected === "пришёл"));

  const typo = gradeDictation("Мы изучаем русский язык", "Мы изачаем русский");
  assert.equal(typo.exactMatch, false);
  assert.equal(typo.totalExpectedWords, 4);
  assert.ok(typo.wordDiff.some((d) => d.op === "typo"));
  assert.ok(typo.wordDiff.some((d) => d.op === "missing" && d.expected === "язык"));
});

test("Stage 54 analyzeMistakes deduplicates items and ranks weak domains/topics", () => {
  const now = Date.UTC(2026, 11, 27, 12, 0, 0);
  const report = analyzeMistakes(
    [
      { domain: "cases", topic: "instrumental", expected: "окно́м", actual: "окно", timestampMs: now - 1000 },
      { domain: "cases", topic: "instrumental", expected: "окно́м", actual: "окном", timestampMs: now },
      { domain: "cases", topic: "genitive", expected: "стола́", actual: "столу", timestampMs: now - 86_400_000 * 5 },
      { domain: "verbs", topic: "aspect", expected: "сде́лать", actual: "де́лать", timestampMs: now - 86_400_000 * 20 },
    ],
    now
  );

  assert.equal(report.totalMistakes, 4);
  assert.equal(report.uniqueItems, 3);
  assert.equal(report.weakDomains[0].domain, "cases");
  assert.equal(report.weakDomains[0].count, 3);
  assert.equal(report.weakTopics[0].topic, "instrumental");
  assert.equal(report.reviewQueue[0].wrongCount, 2);
});

test("Stage 55 scheduleNextReview follows SM-2 progression and resets on lapse", () => {
  const now = Date.UTC(2026, 11, 27, 0, 0, 0);
  const s1 = scheduleNextReview({}, 5, now);
  assert.equal(s1.repetitions, 1);
  assert.equal(s1.intervalDays, 1);
  assert.ok(s1.easeFactor >= 2.5);

  const s2 = scheduleNextReview(s1, 4, now);
  assert.equal(s2.repetitions, 2);
  assert.equal(s2.intervalDays, 6);

  const s3 = scheduleNextReview(s2, 5, now);
  assert.equal(s3.repetitions, 3);
  assert.ok(s3.intervalDays > 6);

  const lapse = scheduleNextReview(s3, 1, now);
  assert.equal(lapse.repetitions, 0);
  assert.equal(lapse.intervalDays, 1);
  assert.ok(lapse.easeFactor >= 1.3);
});

test("Stage 55 buildDailyStudyReport computes goal progress, accuracy, and streak", () => {
  const day = 86_400_000;
  const now = Date.UTC(2026, 11, 27, 12, 0, 0);
  const rep = buildDailyStudyReport(
    [
      { timestampMs: now, durationMinutes: 10, reviewedCount: 10, correctCount: 8 },
      { timestampMs: now - 3600_000, durationMinutes: 6, reviewedCount: 5, correctCount: 5 },
      { timestampMs: now - day, durationMinutes: 15, reviewedCount: 12, correctCount: 10 },
      { timestampMs: now - 2 * day, durationMinutes: 12, reviewedCount: 8, correctCount: 7 },
    ],
    now,
    15
  );

  assert.equal(rep.date, "2026-12-27");
  assert.equal(rep.todayMinutes, 16);
  assert.equal(rep.goalMet, true);
  assert.equal(rep.goalProgressPct, 100);
  assert.equal(rep.todayReviewed, 15);
  assert.equal(rep.todayCorrect, 13);
  assert.equal(rep.accuracyPct, 87);
  assert.equal(rep.streakDays, 3);
});
