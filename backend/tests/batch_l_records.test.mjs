import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

test("Batch L records views exist, state Widget Extension status, and preserve StudyHome gradient + StudyFox", () => {
  const views = readFileSync(new URL("../../App/Records/StudyRecordsViews.swift", import.meta.url), "utf8");
  for (const id of ["screen.statistics", "screen.checkIn", "screen.rewards", "screen.widgets"]) {
    assert.ok(views.includes(id), `Missing ${id}`);
  }
  assert.ok(views.includes("Widget Extension"), "Must clearly state Widget Extension status");

  const home = readFileSync(new URL("../../App/StudyHome.swift", import.meta.url), "utf8");
  assert.ok(home.includes("StudyFox"), "Must preserve StudyFox");
  assert.ok(home.includes("Color(red: 0.16, green: 0.38, blue: 0.89)"), "Must preserve blue-teal gradient");
  assert.ok(home.includes("colorScheme"), "Must support Dark Mode polish");
});
