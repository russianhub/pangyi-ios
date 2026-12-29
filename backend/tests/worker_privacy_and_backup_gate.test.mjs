import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";
import { handleRequest } from "../src/worker.mjs";

test("Real worker /v1/translate enforces R2 DLP privacy bypass even when TRANSLATE_CACHE_ENABLED=true", async () => {
  const env = {
    ENVIRONMENT: "test",
    TRANSLATE_ENABLED: "true",
    TRANSLATE_CACHE_ENABLED: "true",
    REQUIRE_CLIENT_SIGNATURE: "false",
    translateProvider: async (text) => `TR:${text}`
  };

  const privateSamples = [
    "Contact alice@example.com for invoice",
    "ИНН 7707083893 договор поставки",
    "Коммерческое предложение с НДС 20%",
    "Bearer eyJhbGciOiJIUzI1NiJ9.payload123456.sig",
    "Card 4532 0151 1283 0366"
  ];

  for (const text of privateSamples) {
    const res = await handleRequest(
      new Request("https://api.test/v1/translate", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ text, source: "ru", target: "zh-Hans" })
      }),
      env
    );
    assert.equal(res.status, 200);
    assert.equal(
      res.headers.get("X-Pangyi-Translate-Cache"),
      "BYPASS-PRIVATE",
      `Expected BYPASS-PRIVATE for: ${text}`
    );
  }

  // Benign short phrase can use cache when explicitly enabled
  const benignRes = await handleRequest(
    new Request("https://api.test/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ text: "Доброе утро", source: "ru", target: "zh-Hans" })
    }),
    env
  );
  assert.equal(benignRes.status, 200);
  assert.notEqual(benignRes.headers.get("X-Pangyi-Translate-Cache"), "BYPASS-PRIVATE");
});

test("Production D1 backup script aborts immediately without BACKUP_ENCRYPTION_PASSPHRASE", () => {
  const cleanEnv = { ...process.env };
  delete cleanEnv.BACKUP_ENCRYPTION_PASSPHRASE;
  const scriptPath = fileURLToPath(new URL("../scripts/backup_d1.sh", import.meta.url));
  const run = spawnSync("bash", [scriptPath, "production"], {
    cwd: path.resolve(path.dirname(scriptPath), "../.."),
    env: cleanEnv,
    encoding: "utf8"
  });
  assert.notEqual(run.status, 0, "production backup must abort when passphrase is missing");
  assert.match(run.stderr, /BACKUP_ENCRYPTION_PASSPHRASE is mandatory/i);
});

test("deploy-worker.yml enforces mandatory encrypted backup + persistence before production D1 migration", () => {
  const wf = fs.readFileSync(fileURLToPath(new URL("../../.github/workflows/deploy-worker.yml", import.meta.url)), "utf8");
  const bkIdx = wf.indexOf("Mandatory encrypted pre-migration D1 backup");
  const uploadIdx = wf.indexOf("Persist encrypted Production D1 backup artifact");
  const migrateIdx = wf.indexOf("Apply safe additive D1 migration to production database");
  assert.ok(bkIdx > 0 && uploadIdx > bkIdx && migrateIdx > uploadIdx, "Encrypted backup and artifact upload must run strictly before production migration");
  assert.ok(wf.includes("DEV_DB_NEWLY_CREATED"), "Dev backup skip must be gated on explicit empty-DB creation");
  assert.equal(/upload-artifact[\s\S]{0,260}\.sql(?!\.enc)\b/i.test(wf), false, "Must never upload plaintext .sql");
});
