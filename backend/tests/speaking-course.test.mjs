import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const speakingPath = path.resolve(__dirname, "../data/speaking-course.json");
const listeningPath = path.resolve(__dirname, "../data/listening-course.json");

test("speaking-course.json has >= 4 original scenarios (restaurant/shop/directions/campus), >= 6 turns each, 1 of 3 correct, U+0301 stress", () => {
  const data = JSON.parse(fs.readFileSync(speakingPath, "utf8"));
  assert.equal(data.version, 1);
  assert.equal(data.language, "ru");
  assert.ok(data.scenarios.length >= 4);

  const categories = new Set(data.scenarios.map((s) => s.category));
  for (const required of ["restaurant", "shop", "directions", "campus"]) {
    assert.ok(categories.has(required), `missing required scenario category: ${required}`);
  }

  const scenarioIDs = new Set();
  const turnIDs = new Set();

  for (const scn of data.scenarios) {
    assert.ok(!scenarioIDs.has(scn.id));
    scenarioIDs.add(scn.id);
    assert.ok(scn.turns.length >= 6, `${scn.id} must have >= 6 turns`);

    for (const turn of scn.turns) {
      assert.ok(!turnIDs.has(turn.id));
      turnIDs.add(turn.id);
      assert.ok(turn.partnerRu.length > 0 && turn.partnerZh.length > 0);
      assert.ok(
        turn.partnerStressedRu.includes("\u0301") || turn.partnerStressedRu.includes("ё"),
        `${turn.id} partnerStressedRu should include U+0301 or ё`
      );
      assert.equal(turn.options.length, 3, `${turn.id} must have exactly 3 options`);

      const correctCount = turn.options.filter((o) => o.isCorrect === true).length;
      assert.equal(correctCount, 1, `${turn.id} must have strictly 1 correct option`);

      const optIDs = new Set();
      for (const opt of turn.options) {
        assert.ok(!optIDs.has(opt.id));
        optIDs.add(opt.id);
        assert.ok(opt.ruText.length > 0 && opt.zhText.length > 0);
        assert.ok(opt.explanationZh.length > 0 && opt.explanationRu.length > 0);
        assert.ok(
          opt.stressedRu.includes("\u0301") || opt.stressedRu.includes("ё"),
          `${opt.id} stressedRu should include U+0301 or ё`
        );
      }
    }
  }
});

test("speaking-course.json does not copy lines from listening-course.json", () => {
  const speaking = JSON.parse(fs.readFileSync(speakingPath, "utf8"));
  const listening = JSON.parse(fs.readFileSync(listeningPath, "utf8"));

  const listeningLines = new Set();
  for (const dlg of listening.dialogues || []) {
    for (const line of dlg.lines || []) {
      if (line.ruText) listeningLines.add(line.ruText.trim());
    }
  }

  for (const scn of speaking.scenarios) {
    for (const turn of scn.turns) {
      assert.ok(!listeningLines.has(turn.partnerRu.trim()), `copied listening line: ${turn.partnerRu}`);
      for (const opt of turn.options) {
        assert.ok(!listeningLines.has(opt.ruText.trim()), `copied listening line: ${opt.ruText}`);
      }
    }
  }
});
