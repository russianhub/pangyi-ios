import test from "node:test";
import assert from "node:assert/strict";
import { verifyIosUiShards } from "../scripts/verify_ios_ui_shards.mjs";

test("P0-CI: ios.yml UI shards cover 100% of discovered PangyiUITests methods with zero omissions or duplicates", () => {
  const result = verifyIosUiShards();
  assert.equal(result.ok, true, `Shard mismatch: ${JSON.stringify(result)}`);
  assert.ok(result.discoveredCount >= 24, `Expected >=24 UI tests, got ${result.discoveredCount}`);
  assert.deepEqual(result.missing, []);
  assert.deepEqual(result.duplicates, []);
  assert.deepEqual(result.unknown, []);
});
