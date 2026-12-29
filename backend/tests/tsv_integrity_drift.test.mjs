import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const baselinePath = fileURLToPath(new URL("./fixtures/tsv_immutable_baseline.json", import.meta.url));
const baseline = JSON.parse(fs.readFileSync(baselinePath, "utf8"));

function sha256(str) {
  return crypto.createHash("sha256").update(str, "utf8").digest("hex");
}

function readTsvRows(relFromRepoRoot) {
  const full = fileURLToPath(new URL(`../../${relFromRepoRoot}`, import.meta.url));
  const raw = fs.readFileSync(full, "utf8").replace(/^\uFEFF/, "");
  const lines = raw.trimEnd().split(/\r?\n/);
  const header = lines[0].split("\t");
  const rows = lines.slice(1).map((line) => line.split("\t"));
  return { header, rows };
}

test("GEMINI_1080.tsv preserves all 1080 original IDs (A01-01..I08-15), themes, and actions without drift", () => {
  const { header, rows } = readTsvRows(baseline.r1.file);
  assert.equal(header.length, 12);
  assert.equal(rows.length, baseline.r1.expectedRowCount);
  assert.equal(rows[0][0], baseline.r1.firstId);
  assert.equal(rows[rows.length - 1][0], baseline.r1.lastId);
  const ids = new Set(rows.map((r) => r[0]));
  assert.equal(ids.size, baseline.r1.expectedRowCount);

  const immutablePayload = rows.map((r) => `${r[0]}\t${r[1]}\t${r[2]}`).join("\n");
  assert.equal(
    sha256(immutablePayload),
    baseline.r1.immutableSha256,
    "GEMINI_1080.tsv ID/主题/动作 drifted from original baseline"
  );
});

test("GEMINI_1080_R2.tsv preserves all 1080 original IDs (J01-01..Q09-15), themes, actions, and group acceptance criteria without drift", () => {
  const { header, rows } = readTsvRows(baseline.r2.file);
  assert.equal(header.length, 13);
  assert.equal(rows.length, baseline.r2.expectedRowCount);
  assert.equal(rows[0][0], baseline.r2.firstId);
  assert.equal(rows[rows.length - 1][0], baseline.r2.lastId);
  const ids = new Set(rows.map((r) => r[0]));
  assert.equal(ids.size, baseline.r2.expectedRowCount);

  const immutablePayload = rows.map((r) => `${r[0]}\t${r[1]}\t${r[2]}\t${r[3]}`).join("\n");
  assert.equal(
    sha256(immutablePayload),
    baseline.r2.immutableSha256,
    "GEMINI_1080_R2.tsv ID/主题/动作/整组验收 drifted from original baseline"
  );
});
