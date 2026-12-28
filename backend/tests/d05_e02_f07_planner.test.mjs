import test from "node:test";
import assert from "node:assert/strict";

import {
  SYNONYM_CONTRAST_CARDS,
  buildDailyStudyPlan,
  buildExamPracticeSet,
} from "../src/study_planner_engine.mjs";

test("D05-01..05: synonym contrast cards cover all 5 core pairs with valid U+0301 stress", () => {
  assert.equal(SYNONYM_CONTRAST_CARDS.length, 5);
  const badStress = /(?<![АЕЁИОУЫЭЮЯаеёиоуыэюя])\u0301/;
  for (const card of SYNONYM_CONTRAST_CARDS) {
    assert.ok(card.id && card.contrast && card.examples.length >= 1);
    for (const ex of card.examples) {
      assert.equal(badStress.test(ex.ru), false, `bad stress in ${ex.ru}`);
    }
  }
});

test("E02-01..05: daily study plan rejects invalid minutes and prioritizes due reviews over 7 days", () => {
  assert.equal(buildDailyStudyPlan({ dailyMinutes: -5 }).ok, false);
  assert.equal(buildDailyStudyPlan({ dailyMinutes: "" }).ok, false);
  assert.equal(buildDailyStudyPlan({ dailyMinutes: 0 }).ok, false);

  const plan = buildDailyStudyPlan({
    goal: "exam",
    dailyMinutes: 30,
    activeWeekdays: [1, 3, 5],
    dueReviewCount: 20,
    startIsoDate: "2026-12-28", // Monday
  });
  assert.equal(plan.ok, true);
  assert.equal(plan.days.length, 7);
  const activeDays = plan.days.filter((d) => d.active);
  assert.equal(activeDays.length, 3);
  assert.equal(activeDays[0].reviewMinutes, 20);
  assert.equal(activeDays[0].remainingMinutes, 10);
  assert.ok(activeDays[0].newWordMinutes + activeDays[0].listeningMinutes === 10);
});

test("F07-02..05: exam set filters combined criteria and never duplicates to pad shortfall", () => {
  const bank = [
    { id: "q1", skill: "grammar", topic: "case", level: "A2" },
    { id: "q1", skill: "grammar", topic: "case", level: "A2" }, // duplicate
    { id: "q2", skill: "grammar", topic: "aspect", level: "B1" },
    { id: "q3", skill: "listening", topic: "motion", level: "B1" },
  ];
  const res = buildExamPracticeSet(bank, {
    skills: ["grammar"],
    topics: ["case", "aspect"],
    requestedCount: 5,
    mode: "timed",
  });
  assert.equal(res.matchedCount, 2);
  assert.equal(res.selectedCount, 2);
  assert.equal(res.shortfall, 3);
  assert.equal(res.mode, "timed");
  assert.equal(res.timeLimitMinutes, 3);
  assert.deepEqual(res.items.map((x) => x.id), ["q1", "q2"]);
});
