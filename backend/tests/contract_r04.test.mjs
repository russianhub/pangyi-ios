import test from "node:test";
import assert from "node:assert/strict";
import { handleRequest } from "../src/worker.mjs";

function post(path, body, raw = false) {
  return new Request(`https://contract.invalid${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: raw ? body : JSON.stringify(body)
  });
}

test("R04 contract: rejects non-POST and unknown routes cleanly", async () => {
  const getRes = await handleRequest(new Request("https://contract.invalid/v1/translate", { method: "GET" }));
  assert.equal(getRes.status, 405);

  const notFound = await handleRequest(post("/v1/nonexistent", {}));
  assert.equal(notFound.status, 404);
});

test("R04 contract: malformed JSON returns 400 without leaking stack", async () => {
  const res = await handleRequest(post("/v1/translate", "{bad json", true));
  assert.equal(res.status, 400);
  const data = await res.json();
  assert.equal(typeof data.error, "string");
});

test("R04 contract: translate validates empty, oversized (>300 scalars), and invalid direction", async () => {
  const emptyRes = await handleRequest(post("/v1/translate", { text: "   ", source: "ru", target: "zh-Hans" }));
  assert.equal(emptyRes.status, 422);
  assert.equal((await emptyRes.json()).error, "invalid_text");

  const tooLongRes = await handleRequest(post("/v1/translate", { text: "а".repeat(301), source: "ru", target: "zh-Hans" }));
  assert.equal(tooLongRes.status, 422);
  assert.equal((await tooLongRes.json()).error, "invalid_text");

  const sameLangRes = await handleRequest(post("/v1/translate", { text: "Привет", source: "ru", target: "ru" }));
  assert.equal(sameLangRes.status, 422);
  assert.equal((await sameLangRes.json()).error, "invalid_direction");
});

test("R04 contract: disabled translation invokes zero AI calls and returns 429", async () => {
  let aiCalls = 0;
  const env = {
    TRANSLATE_ENABLED: "false",
    AI: {
      async run() {
        aiCalls += 1;
        return { translated_text: "should not run" };
      }
    }
  };
  const res = await handleRequest(post("/v1/translate", { text: "Привет", source: "ru", target: "zh-Hans" }), env);
  assert.equal(res.status, 429);
  assert.equal((await res.json()).error, "translate_disabled");
  assert.equal(aiCalls, 0);
});

test("R04 contract: upstream translation failure and empty output map to 502", async () => {
  const failRes = await handleRequest(
    post("/v1/translate", { text: "Привет", source: "ru", target: "zh-Hans" }),
    {
      TRANSLATE_ENABLED: "true",
      async translateProvider() {
        throw new Error("simulated upstream 500");
      }
    }
  );
  assert.equal(failRes.status, 502);
  assert.equal((await failRes.json()).error, "upstream_translation_failed");

  const blankRes = await handleRequest(
    post("/v1/translate", { text: "Привет", source: "ru", target: "zh-Hans" }),
    {
      TRANSLATE_ENABLED: "true",
      async translateProvider() {
        return "   ";
      }
    }
  );
  assert.equal(blankRes.status, 502);
  assert.equal((await blankRes.json()).error, "empty_upstream_translation");
});

test("R04 contract: lookup validates query length and context length", async () => {
  const emptyQ = await handleRequest(post("/v1/lookup", { query: "   " }));
  assert.equal(emptyQ.status, 422);

  const longQ = await handleRequest(post("/v1/lookup", { query: "к".repeat(121) }));
  assert.equal(longQ.status, 422);

  const longCtx = await handleRequest(post("/v1/lookup", { query: "книга", context: "а".repeat(501) }));
  assert.equal(longCtx.status, 422);
  assert.equal((await longCtx.json()).error, "invalid_context");
});

test("R04 contract: all static course routes return 200 JSON with no-store cache header", async () => {
  const routes = [
    "/v1/alphabet",
    "/v1/wordbooks",
    "/v1/grammar",
    "/v1/morphology",
    "/v1/listening",
    "/v1/speaking",
    "/v1/exams",
    "/v1/lexicon",
    "/v1/assist",
    "/v1/resources",
    "/v1/reading/list",
    "/v1/reading/news"
  ];
  for (const route of routes) {
    const res = await handleRequest(post(route, {}));
    assert.equal(res.status, 200, `Expected 200 for ${route}`);
    assert.equal(res.headers.get("Cache-Control"), "no-store", `Expected no-store on ${route}`);
    const body = await res.json();
    assert.equal(typeof body, "object");
  }
});
