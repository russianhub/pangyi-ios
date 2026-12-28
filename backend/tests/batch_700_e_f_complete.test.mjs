import test from "node:test";
import assert from "node:assert/strict";

import {
  insertAtCursorSelection,
  mergeDueReviewsAcrossWordbooks,
  createAudioPlaybackState,
  gradeMockExamSubmission,
} from "../src/learning_loop_complete_engine.mjs";

test("E04/E06/E08: cursor selection replace, cross-book due merge & audio playback speed clamp", () => {
  const edited = insertAtCursorSelection("привет мир", { start: 6, end: 10, insert: " ёлка" });
  assert.equal(edited.text, "привет ёлка");
  assert.equal(edited.cursor, 11);

  const merged = mergeDueReviewsAcrossWordbooks([
    { senseId: "s-kniga", bookId: "b1", dueAtMs: 2000 },
    { senseId: "s-kniga", bookId: "b2", dueAtMs: 1000 },
    { senseId: "s-dom", bookId: "b1", dueAtMs: 1500 },
  ]);
  assert.equal(merged.length, 2);
  assert.equal(merged[0].senseId, "s-kniga");
  assert.equal(merged[0].dueAtMs, 1000);
  assert.deepEqual(merged[0].sourceBooks.sort(), ["b1", "b2"]);

  const pb = createAudioPlaybackState({ totalLines: 6, initialLine: 99, speed: 0.7 });
  assert.equal(pb.currentLine, 5);
  assert.equal(pb.speed, 0.75);
});

test("F06/F07: mock exam grader computes overall pass threshold & per-skill breakdown", () => {
  const qs = [
    { id: "q1", skill: "grammar", answer: "A" },
    { id: "q2", skill: "grammar", answer: "B" },
    { id: "q3", skill: "reading", answer: "C" },
  ];
  const res = gradeMockExamSubmission(qs, { q1: "A", q2: "X", q3: "C" }, { passPct: 66 });
  assert.equal(res.total, 3);
  assert.equal(res.correct, 2);
  assert.equal(res.scorePct, 66.7);
  assert.equal(res.passed, true);
  assert.deepEqual(res.wrongIds, ["q2"]);
  assert.equal(res.skillBreakdown.grammar.pct, 50);
  assert.equal(res.skillBreakdown.reading.pct, 100);
});
