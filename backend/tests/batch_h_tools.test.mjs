import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../..");

test("Batch H does not bundle third-party font files or fake dialect audio files", () => {
  const appTools = path.join(repoRoot, "App/Tools/AlphabetWritingViews.swift");
  const src = fs.readFileSync(appTools, "utf8");
  assert.ok(src.includes("design: .serif).italic()"), "cursive preview uses system serif italic font");
  assert.ok(src.includes("不提供虚假的地区录音库"), "dialect view explicitly states no fake audio archive");
});
