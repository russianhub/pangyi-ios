import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const repoRoot = join(fileURLToPath(new URL(".", import.meta.url)), "../..");

function walkSwift(dir) {
  let out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out = out.concat(walkSwift(p));
    else if (name.endsWith(".swift")) out.push(p);
  }
  return out;
}

test("Batch N audit: all 62 catalog IDs available, STATUS.tsv complete without forbidden status, pbxproj registers all App Swift files", () => {
  const catalog = readFileSync(join(repoRoot, "App/LearningCatalog.swift"), "utf8");
  const ids = [...catalog.matchAll(/\.init\("([^"]+)"/g)].map((m) => m[1]);
  assert.equal(ids.length, 62);

  const hub = readFileSync(join(repoRoot, "App/LearningHub.swift"), "utf8");
  const availSection = hub.split("private extension LearningFeature")[1].split("struct LearningStack")[0];
  for (const id of ids) {
    assert.ok(availSection.includes(`"${id}"`), `ID ${id} missing from LearningHub available`);
  }

  const status = readFileSync(join(repoRoot, "STATUS.tsv"), "utf8");
  assert.ok(!status.includes("已验证"), "STATUS.tsv must never contain 已验证");
  const rows = status.trim().split("\n").slice(1);
  assert.equal(rows.length, ids.length);
  const statusIds = new Set(rows.map((r) => r.split("\t")[0]));
  for (const id of ids) {
    assert.ok(statusIds.has(id), `STATUS.tsv missing ${id}`);
  }

  const pbx = readFileSync(join(repoRoot, "Pangyi.xcodeproj/project.pbxproj"), "utf8");
  const appSwifts = walkSwift(join(repoRoot, "App")).map((p) => relative(join(repoRoot, "App"), p).replace(/\\/g, "/"));
  for (const f of appSwifts) {
    assert.ok(pbx.includes(f), `Unregistered Swift file in pbxproj: ${f}`);
  }

  const appSwift = readFileSync(join(repoRoot, "App/PangyiApp.swift"), "utf8");
  assert.ok(appSwift.includes("https://pangyi-ios-api.knm376870.workers.dev"), "Production worker URL must remain intact");
});
