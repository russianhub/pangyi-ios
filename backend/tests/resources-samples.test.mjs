import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { handleRequest } from "../src/worker.mjs";

test("POST /v1/resources returns original samples with U+0301 and zero external media URLs", async () => {
  const rawText = readFileSync(new URL("../data/resources-samples.json", import.meta.url), "utf8");
  assert.ok(!rawText.includes("http://") && !rawText.includes("https://"), "Must not contain external media URLs");
  const raw = JSON.parse(rawText);
  assert.equal(raw.sourceLabel, "旁译原创示例");
  assert.ok(raw.libraryTexts.length >= 2);
  assert.ok(raw.videoDialogues.length >= 1);
  assert.ok(raw.filmWords.length >= 4);
  assert.ok(raw.podcastEpisodes.length >= 1);
  assert.ok(rawText.includes("\u0301"));

  const req = new Request("https://pangyi-ios-api.knm376870.workers.dev/v1/resources", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: "{}"
  });
  const res = await handleRequest(req, {});
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.filmWords.length, raw.filmWords.length);
});
