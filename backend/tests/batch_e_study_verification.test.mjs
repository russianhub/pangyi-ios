import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";

import { scheduleNextReview, analyzeMistakes } from "../src/study_loop_engines.mjs";

const diagnosticPack = JSON.parse(
  fs.readFileSync(path.resolve("backend/data/placement-diagnostic.json"), "utf8")
);

test("E01-03/04/05/06: placement diagnostic pack has >=10 unique verified questions across alphabet, reading & case", () => {
  const qs = diagnosticPack.questions || [];
  assert.ok(qs.length >= 10, `expected >= 10 questions, got ${qs.length}`);
  const sample10 = qs.slice(0, 10);
  assert.equal(new Set(sample10.map((q) => q.id)).size, 10);
  const domains = new Set(qs.map((q) => q.domain));
  assert.ok(domains.size >= 3, `expected >= 3 domains, got ${[...domains]}`);
});

test("E04-02/05: SM-2 review scheduler distinguishes lapse vs recall and orders earliest due first", () => {
  const baseMs = Date.parse("2026-12-27T12:00:00Z");
  const forgot = scheduleNextReview({ intervalDays: 6, easeFactor: 2.5, repetitions: 2 }, 1, baseMs);
  const remembered = scheduleNextReview({ intervalDays: 6, easeFactor: 2.5, repetitions: 2 }, 4, baseMs);
  assert.ok(forgot.intervalDays < remembered.intervalDays);

  const dueQueue = [
    { id: "w-later", nextReviewAt: remembered.nextReviewAt },
    { id: "w-soon", nextReviewAt: forgot.nextReviewAt },
  ].sort((a, b) => a.nextReviewAt - b.nextReviewAt);
  assert.equal(dueQueue[0].id, "w-soon");
});

test("E05-04/05/06: mistake analyzer accumulates repeated errors and ranks weak domains/topics", () => {
  const nowIso = "2026-12-27T12:00:00Z";
  const result = analyzeMistakes([
    { id: "m1", domain: "case", topic: "prepositional", timestamp: nowIso },
    { id: "m1", domain: "case", topic: "prepositional", timestamp: nowIso },
    { id: "m2", domain: "verb", topic: "aspect", timestamp: "2026-12-20T12:00:00Z" },
  ], nowIso);
  assert.ok(result.weakDomains.length >= 1);
  assert.equal(result.weakDomains[0].domain, "case");
  assert.ok(result.totalMistakes >= 2);
});
