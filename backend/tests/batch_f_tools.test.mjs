import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const workerPath = path.resolve(__dirname, "../src/worker.mjs");

test("Batch F adds zero paid models or cloud OCR/ASR endpoints to worker.mjs", () => {
  const src = fs.readFileSync(workerPath, "utf8");
  assert.ok(!src.includes("/v1/ocr"), "OCR must stay strictly on-device");
  assert.ok(!src.includes("/v1/transcribe"), "Audio transcription must stay strictly on-device");
  assert.ok(src.includes("/v1/translate"), "existing translate route remains intact");
});
