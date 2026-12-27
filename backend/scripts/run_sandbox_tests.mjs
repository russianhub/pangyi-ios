/**
 * Single-command verifier for all backend Node.js test suites in environments without Node 22+ `node:sqlite`.
 * Runs every non-SQLite suite via `node --test` and clearly reports any suites deferred to Node 22+.
 */
import fs from "node:fs";
import path from "node:path";
import { spawnSync } from "node:child_process";

const TESTS_DIR = path.resolve("backend/tests");
const SQLITE_SUITES = new Set([
  "auth_arena.test.mjs",
  "billing.test.mjs",
  "leaderboard_privacy.test.mjs",
  "unified_cross_platform.test.mjs",
  "worker.test.mjs",
]);

const allTests = fs.readdirSync(TESTS_DIR)
  .filter((f) => f.endsWith(".test.mjs"))
  .sort();

const runnable = allTests.filter((f) => !SQLITE_SUITES.has(f)).map((f) => path.join(TESTS_DIR, f));
const deferred = allTests.filter((f) => SQLITE_SUITES.has(f));

console.log(`Found ${allTests.length} test suites: ${runnable.length} runnable on ${process.version}, ${deferred.length} deferred (requires Node 22+ node:sqlite).`);
console.log(`Deferred: ${deferred.join(", ")}`);

const res = spawnSync(process.execPath, ["--test", ...runnable], {
  stdio: "inherit",
});

process.exit(res.status ?? 1);
