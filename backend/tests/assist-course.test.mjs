import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { handleRequest } from "../src/worker.mjs";

test("POST /v1/assist returns original Slavic phrases, tutor QA, and dialogue prompts with U+0301", async () => {
  const raw = JSON.parse(readFileSync(new URL("../data/assist-course.json", import.meta.url), "utf8"));
  assert.equal(raw.version, 1);
  assert.equal(raw.sourceLabel, "旁译原创示例");
  assert.ok(raw.slavicPhrases.length >= 6);
  assert.ok(raw.tutorQA.length >= 5);
  assert.ok(raw.dialoguePrompts.length >= 3);
  for (const p of raw.slavicPhrases) {
    assert.ok(p.ru.includes("\u0301"), `Expected U+0301 in ${p.id}`);
    assert.ok(p.pl && p.cs && p.sr && p.bg);
  }
  const req = new Request("https://pangyi-ios-api.knm376870.workers.dev/v1/assist", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" });
  const res = await handleRequest(req, {});
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.slavicPhrases.length, raw.slavicPhrases.length);
});
