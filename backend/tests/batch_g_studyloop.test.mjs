import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const wordbooksPath = path.resolve(__dirname, "../data/wordbooks.json");

test("Batch G reuses existing wordbooks.json with valid word entries", () => {
  const data = JSON.parse(fs.readFileSync(wordbooksPath, "utf8"));
  assert.equal(data.version, 1);
  assert.ok(Array.isArray(data.books) && data.books.length >= 1);
  const totalWords = data.books.reduce((s, b) => s + (b.words?.length || 0), 0);
  assert.ok(totalWords >= 10);
});
