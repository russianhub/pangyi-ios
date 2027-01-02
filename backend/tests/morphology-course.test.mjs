import test from "node:test";
import assert from "node:assert/strict";
import { handleRequest } from "../src/worker.mjs";

test("POST /v1/morphology returns static morphology course without invoking AI or DB", async () => {
  const env = {
    AI: {
      run() {
        throw new Error("AI should not be invoked for /v1/morphology");
      }
    },
    DB: {
      prepare() {
        throw new Error("DB should not be invoked for /v1/morphology");
      }
    }
  };

  const request = new Request("https://example.invalid/v1/morphology", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({})
  });

  const response = await handleRequest(request, env);
  assert.equal(response.status, 200);
  assert.match(response.headers.get("content-type") || "", /application\/json/i);
  assert.equal(response.headers.get("cache-control"), "no-store");

  const body = await response.json();
  assert.equal(body.version, 1);
  assert.equal(body.language, "ru");
  assert.equal(Array.isArray(body.paradigms), true);
  assert.equal(body.paradigms.length, 18);
  assert.equal(body.paradigms[0].id, "kniga");

  assert.equal(Array.isArray(body.questions), true);
  assert.equal(body.questions.length, 315);
  assert.equal(body.questions.filter((q) => q.kind === "stress").length, 118);
  assert.equal(body.questions.filter((q) => q.kind === "formOrGrammar").length, 197);

  const cjk = /[\u4e00-\u9fff]/;
  for (const q of body.questions) {
    const ruOptions = q.optionsRu ?? q.options;
    assert.equal(ruOptions.length, 3);
    assert.equal(new Set(ruOptions.map((o) => o.trim())).size, 3);
    for (const option of ruOptions) {
      assert.equal(cjk.test(option), false, `Russian option leaked CJK in ${q.id}: ${option}`);
    }
  }
});

test("GET /v1/morphology returns 405 method_not_allowed", async () => {
  const request = new Request("https://example.invalid/v1/morphology", {
    method: "GET"
  });
  const response = await handleRequest(request, {});
  assert.equal(response.status, 405);
  const body = await response.json();
  assert.equal(body.error, "method_not_allowed");
});

test("POST /v1/morphology rejects non-JSON content type with 400", async () => {
  const request = new Request("https://example.invalid/v1/morphology", {
    method: "POST",
    headers: { "Content-Type": "text/plain" },
    body: "{}"
  });
  const response = await handleRequest(request, {});
  assert.equal(response.status, 400);
  const body = await response.json();
  assert.equal(body.error, "invalid_content_type");
});
