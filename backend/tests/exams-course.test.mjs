import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const examsPath = path.resolve(__dirname, "../data/exams-course.json");

test("exams-course.json has >= 24 original questions covering 专四/专八/等级考试 with unique answers and U+0301 stress", () => {
  const data = JSON.parse(fs.readFileSync(examsPath, "utf8"));
  assert.equal(data.version, 1);
  assert.equal(data.language, "ru");
  assert.ok(data.questions.length >= 24);
  assert.ok(data.noticeZh.includes("旁译原创示例"));

  const ids = new Set();
  const types = new Set();
  for (const q of data.questions) {
    assert.ok(!ids.has(q.id));
    ids.add(q.id);
    types.add(q.examType);
    assert.equal(q.options.length, 4);
    assert.equal(new Set(q.options).size, 4);
    assert.ok(q.correctIndex >= 0 && q.correctIndex < 4);
    assert.ok(q.explanationZh.length > 0 && q.explanationRu.length > 0);
    assert.ok(q.promptRu.includes("\u0301") || q.promptRu.includes("ё"));
  }
  assert.ok(types.has("专四") && types.has("专八") && types.has("等级考试"));
});
