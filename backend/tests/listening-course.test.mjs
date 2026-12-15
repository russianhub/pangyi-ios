import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const dataPath = path.resolve(__dirname, "../data/listening-course.json");

test("listening-course.json has 6 dialogues with >= 6 lines each and unique IDs", () => {
  const payload = JSON.parse(fs.readFileSync(dataPath, "utf8"));
  assert.equal(payload.version, 1);
  assert.equal(payload.language, "ru");
  assert.equal(payload.dialogues.length, 6);

  const seenDialogues = new Set();
  const seenLines = new Set();
  for (const dlg of payload.dialogues) {
    assert.equal(seenDialogues.has(dlg.id), false);
    seenDialogues.add(dlg.id);
    assert.ok(dlg.lines.length >= 6, `Dialogue ${dlg.id} must have >= 6 lines`);
    for (const line of dlg.lines) {
      assert.equal(seenLines.has(line.id), false);
      seenLines.add(line.id);
      assert.ok(line.ruText.trim().length > 0);
      assert.ok(line.zhText.trim().length > 0);
    }
  }
});
