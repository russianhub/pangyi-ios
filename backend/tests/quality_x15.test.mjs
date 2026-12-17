import test from "node:test";
import assert from "node:assert/strict";
import { auditContentDirectory } from "../scripts/content_factory_audit.mjs";

test("X14/X15 quality gate: all backend/data JSON datasets parse cleanly with zero misplaced U+0301", () => {
  const result = auditContentDirectory("backend/data");
  assert.ok(result.fileCount >= 11, `Expected at least 11 datasets, got ${result.fileCount}`);
  assert.deepEqual(result.errors, []);
  const totalAccents = result.report.reduce((sum, r) => sum + r.accentCount, 0);
  assert.ok(totalAccents >= 500, `Expected rich U+0301 stress coverage (>= 500), got ${totalAccents}`);
});
