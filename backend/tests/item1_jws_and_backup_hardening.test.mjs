import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
const BACKUP_SCRIPT = fileURLToPath(new URL("../scripts/backup_d1.sh", import.meta.url));
const DEPLOY_YML = fileURLToPath(new URL("../../.github/workflows/deploy-worker.yml", import.meta.url));

if (!globalThis.crypto) globalThis.crypto = webcrypto;

import { verifyAppleStoreKitJws } from "../src/apple_jws.mjs";
import { handleRequest } from "../src/worker.mjs";
import { getStoreKitTestFixture } from "./helpers/apple_jws_fixture.mjs";

const BUNDLE_ID = "com.russianhub.pangyi.ios";
const YEARLY_ID = "com.russianhub.pangyi.ios.pro.yearly";
const LIFETIME_ID = "com.russianhub.pangyi.ios.pro.lifetime";

function b64url(input) {
  const bytes = input instanceof Uint8Array ? input : new TextEncoder().encode(input);
  return Buffer.from(bytes).toString("base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

async function makeBearerToken(userId, secret) {
  const header = b64url(JSON.stringify({ alg: "HS256", typ: "JWT" }));
  const payload = b64url(JSON.stringify({ sub: userId, exp: Math.floor(Date.now() / 1000) + 3600 }));
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${header}.${payload}`)));
  return `${header}.${payload}.${b64url(sig)}`;
}

function makeMockBillingEnv(fixture) {
  const txs = new Map();
  const entitlements = new Map();
  const users = new Map([
    ["u_1", { id: "u_1", username: "u1", display_name: "U1", platform: "ios" }],
    ["u_2", { id: "u_2", username: "u2", display_name: "U2", platform: "ios" }]
  ]);
  const DB = {
    prepare(sql) {
      let params = [];
      return {
        bind(...p) { params = p; return this; },
        async first() {
          if (sql.includes("FROM users WHERE id =")) return users.get(params[0]) || null;
          if (sql.includes("FROM billing_subscription_chains")) return txs.get(`chain:${params[0]}`) || null;
          if (sql.includes("FROM entitlement_transactions WHERE transaction_id =")) {
            const row = txs.get(`tx:${params[0]}`) || null;
            if (row && sql.includes("user_id != ?2") && row.user_id === params[1]) return null;
            return row;
          }
          if (sql.includes("FROM entitlement_transactions WHERE original_transaction_id =")) {
            const row = txs.get(`orig:${params[0]}`) || null;
            if (row && sql.includes("user_id != ?2") && row.user_id === params[1]) return null;
            return row;
          }
          if (sql.includes("FROM user_entitlements WHERE user_id =")) return entitlements.get(params[0]) || null;
          if (sql.includes("FROM user_daily_usage")) return { count: 0 };
          return null;
        },
        async run() {
          if (sql.includes("INSERT OR IGNORE INTO billing_subscription_chains")) {
            const [origId, ownerId, latestTx, productId, environment] = params;
            if (!txs.has(`chain:${origId}`)) {
              txs.set(`chain:${origId}`, { original_transaction_id: origId, owner_user_id: ownerId, latest_transaction_id: latestTx, product_id: productId, environment });
              return { meta: { changes: 1 } };
            }
            return { meta: { changes: 0 } };
          } else if (sql.includes("INSERT OR IGNORE INTO entitlement_transactions") || sql.includes("INSERT OR REPLACE INTO entitlement_transactions")) {
            const [txId, origId, userId, productId, environment, purchasedAt, expiresAt, jwsSha256] = params;
            if (!txs.has(`tx:${txId}`)) {
              const row = { transaction_id: txId, original_transaction_id: origId, user_id: userId, product_id: productId, environment, purchased_at: purchasedAt, expires_at: expiresAt, raw_jws_sha256: jwsSha256 };
              txs.set(`tx:${txId}`, row);
              if (!txs.has(`orig:${origId}`)) txs.set(`orig:${origId}`, row);
              return { meta: { changes: 1 } };
            }
            return { meta: { changes: 0 } };
          } else if (sql.includes("INSERT INTO user_entitlements")) {
            const [userId, tier, planId, status, isLifetime, expiresAt, origTx, latestTx, updatedAt] = params;
            const source = "app_store";
            entitlements.set(userId, { user_id: userId, tier, plan_id: planId, source, status, is_lifetime: isLifetime, expires_at: expiresAt, original_transaction_id: origTx, latest_transaction_id: latestTx, updated_at: updatedAt });
          }
          return { meta: { changes: 1 } };
        },
        async all() { return { results: [] }; }
      };
    }
  };
  return {
    env: {
      ENVIRONMENT: "production",
      APPLE_ROOT_CA_SHA256: fixture.rootPin,
      AUTH_JWT_SECRET: "item1-strict-jws-secret",
      DB
    },
    txs,
    entitlements
  };
}

test("Item 1: verifyAppleStoreKitJws strictly rejects missing/unknown/wrong-type required claims and tampered JWS (401)", async () => {
  const fixture = await getStoreKitTestFixture();
  const now = Date.now();
  const base = {
    productId: YEARLY_ID,
    bundleId: BUNDLE_ID,
    transactionId: "tx_strict_1",
    originalTransactionId: "orig_strict_1",
    environment: "Production",
    purchaseDate: now - 60_000,
    expiresDate: now + 365 * 86400_000
  };
  const opts = { expectedProductId: YEARLY_ID, expectedBundleId: BUNDLE_ID, env: { APPLE_ROOT_CA_SHA256: fixture.rootPin }, nowMs: now };

  // 1. Tampered JWS -> strict 401 invalid_jws_signature
  const validJws = await fixture.signTransaction(base);
  const [h, , sig] = validJws.split(".");
  const tamperedPayload = b64url(JSON.stringify({ ...base, productId: LIFETIME_ID }));
  const rTamper = await verifyAppleStoreKitJws(`${h}.${tamperedPayload}.${sig}`, opts);
  assert.equal(rTamper.ok, false);
  assert.equal(rTamper.status, 401);
  assert.equal(rTamper.error, "invalid_jws_signature");

  // 2. Missing environment
  const { environment: _e, ...noEnv } = base;
  const rNoEnv = await verifyAppleStoreKitJws(await fixture.signTransaction(noEnv), opts);
  assert.equal(rNoEnv.ok, false);
  assert.equal(rNoEnv.error, "invalid_jws_environment");

  // 3. Unknown environment
  const rBadEnv = await verifyAppleStoreKitJws(await fixture.signTransaction({ ...base, environment: "Staging" }), opts);
  assert.equal(rBadEnv.ok, false);
  assert.equal(rBadEnv.error, "invalid_jws_environment");

  // 4. Missing / wrong-type transactionId
  const { transactionId: _t, ...noTx } = base;
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction(noTx), opts)).error, "missing_jws_transaction_id");
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction({ ...base, transactionId: { bad: true } }), opts)).error, "missing_jws_transaction_id");

  // 5. Missing / wrong-type originalTransactionId
  const { originalTransactionId: _o, ...noOrig } = base;
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction(noOrig), opts)).error, "missing_jws_original_transaction_id");
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction({ ...base, originalTransactionId: false }), opts)).error, "missing_jws_original_transaction_id");

  // 6. Missing / string / out-of-range purchaseDate
  const { purchaseDate: _p, ...noPurchase } = base;
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction(noPurchase), opts)).error, "invalid_jws_purchase_date");
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction({ ...base, purchaseDate: "2026-01-01" }), opts)).error, "invalid_jws_purchase_date");
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction({ ...base, purchaseDate: -1 }), opts)).error, "invalid_jws_purchase_date");
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction({ ...base, purchaseDate: now + 10 * 86400_000 }), opts)).error, "invalid_jws_purchase_date");

  // 7. Invalid expiresDate (wrong type or <= purchaseDate)
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction({ ...base, expiresDate: "2027-01-01" }), opts)).error, "invalid_jws_expires_date");
  assert.equal((await verifyAppleStoreKitJws(await fixture.signTransaction({ ...base, expiresDate: base.purchaseDate - 1000 }), opts)).error, "invalid_jws_expires_date");
});

test("Item 1: /v1/billing/ios/sync forbids client/default fallback, keeps DB unchanged on rejection, and handles idempotent retries", async () => {
  const fixture = await getStoreKitTestFixture();
  const { env, txs, entitlements } = makeMockBillingEnv(fixture);
  const token1 = await makeBearerToken("u_1", env.AUTH_JWT_SECRET);
  const token2 = await makeBearerToken("u_2", env.AUTH_JWT_SECRET);
  const now = Date.now();

  const postSync = (token, body) =>
    handleRequest(
      new Request("https://api.test/v1/billing/ios/sync", {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
        body: JSON.stringify(body)
      }),
      env
    );

  // Non-lifetime JWS missing expiresDate MUST fail even when client sends expiresAt
  const jwsNoExp = await fixture.signTransaction({
    productId: YEARLY_ID,
    bundleId: BUNDLE_ID,
    transactionId: "tx_no_exp",
    originalTransactionId: "orig_no_exp",
    environment: "Production",
    purchaseDate: now - 60_000
  });
  const rNoExp = await postSync(token1, {
    productId: YEARLY_ID,
    transactionId: "tx_no_exp",
    originalTransactionId: "orig_no_exp",
    bundleId: BUNDLE_ID,
    expiresAt: new Date(now + 365 * 86400_000).toISOString(),
    jwsRepresentation: jwsNoExp
  });
  assert.equal(rNoExp.status, 422);
  assert.equal((await rNoExp.json()).error, "missing_jws_expires_date");
  assert.equal(entitlements.size, 0, "DB entitlements must remain untouched after missing expiresDate rejection");
  assert.equal(txs.size, 0, "DB transactions must remain untouched after missing expiresDate rejection");

  // Tampered JWS -> 401 invalid_jws_signature and DB untouched
  const validYearlyJws = await fixture.signTransaction({
    productId: YEARLY_ID,
    bundleId: BUNDLE_ID,
    transactionId: "tx_valid_1",
    originalTransactionId: "orig_valid_1",
    environment: "Production",
    purchaseDate: now - 60_000,
    expiresDate: now + 365 * 86400_000
  });
  const parts = validYearlyJws.split(".");
  const rTamper = await postSync(token1, {
    productId: YEARLY_ID,
    transactionId: "tx_valid_1",
    bundleId: BUNDLE_ID,
    jwsRepresentation: `${parts[0]}.${b64url(JSON.stringify({ productId: YEARLY_ID, bundleId: BUNDLE_ID, transactionId: "tx_valid_1", originalTransactionId: "orig_valid_1", environment: "Production", purchaseDate: now, expiresDate: now + 999999999 }))}.${parts[2]}`
  });
  assert.equal(rTamper.status, 401);
  assert.equal((await rTamper.json()).error, "invalid_jws_signature");
  assert.equal(entitlements.size, 0, "DB entitlements must remain untouched after tampered JWS");

  // Revoked JWS -> 403 and DB untouched
  const revokedJws = await fixture.signTransaction({
    productId: YEARLY_ID,
    bundleId: BUNDLE_ID,
    transactionId: "tx_rev_1",
    originalTransactionId: "orig_rev_1",
    environment: "Production",
    purchaseDate: now - 60_000,
    expiresDate: now + 365 * 86400_000,
    revocationDate: now - 1000
  });
  const rRev = await postSync(token1, {
    productId: YEARLY_ID,
    transactionId: "tx_rev_1",
    bundleId: BUNDLE_ID,
    jwsRepresentation: revokedJws
  });
  assert.equal(rRev.status, 403);
  assert.equal((await rRev.json()).error, "jws_transaction_revoked");
  assert.equal(entitlements.size, 0, "DB entitlements must remain untouched after revoked JWS");

  // Valid JWS -> 200, then idempotent repeat submission -> 200 with identical entitlement
  const rOk1 = await postSync(token1, {
    productId: YEARLY_ID,
    transactionId: "tx_valid_1",
    bundleId: BUNDLE_ID,
    jwsRepresentation: validYearlyJws
  });
  assert.equal(rOk1.status, 200);
  const entSnapshot1 = JSON.stringify(entitlements.get("u_1"));

  const rOk2 = await postSync(token1, {
    productId: YEARLY_ID,
    transactionId: "tx_valid_1",
    bundleId: BUNDLE_ID,
    jwsRepresentation: validYearlyJws
  });
  assert.equal(rOk2.status, 200);
  assert.equal(entitlements.get("u_1").expires_at, JSON.parse(entSnapshot1).expires_at);
  assert.equal(entitlements.get("u_1").tier, "pro");

  // Cross-account replay -> 409 and u_2 remains free (untouched)
  const rCross = await postSync(token2, {
    productId: YEARLY_ID,
    transactionId: "tx_valid_1",
    bundleId: BUNDLE_ID,
    jwsRepresentation: validYearlyJws
  });
  assert.equal(rCross.status, 409);
  assert.equal((await rCross.json()).error, "transaction_owned_by_another_account");
  assert.equal(entitlements.has("u_2"), false, "u_2 entitlement must remain untouched after cross-account rejection");
});

test("Item 1: backup_d1.sh runs real AES-256 encryption, decrypt byte-parity, and temp-SQLite restore drill, and fails closed without passphrase", () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-backup-drill-"));
  const outDir = path.join(tmpDir, "backups");
  const sampleSql = path.join(tmpDir, "sample.sql");
  fs.writeFileSync(
    sampleSql,
    "CREATE TABLE users (id TEXT PRIMARY KEY, name TEXT);\nINSERT INTO users VALUES ('u1', 'Test');\n",
    "utf8"
  );

  try {
    // 1. Existing dev in CI without passphrase MUST fail closed
    const failDevCi = spawnSync("bash", [BACKUP_SCRIPT, "dev", "--from-file", sampleSql], {
      env: { ...process.env, CI: "true", BACKUP_OUT_DIR: outDir, BACKUP_ENCRYPTION_PASSPHRASE: "" },
      encoding: "utf8"
    });
    assert.notEqual(failDevCi.status, 0, "CI dev backup without passphrase must fail");
    assert.match(failDevCi.stderr, /BACKUP_ENCRYPTION_PASSPHRASE is mandatory/i);

    // 2. Valid encrypted backup + decrypt parity + temp-SQLite restore drill succeeds and leaves ZERO plaintext .sql
    const okRun = spawnSync("bash", [BACKUP_SCRIPT, "dev", "--from-file", sampleSql], {
      env: { ...process.env, CI: "true", BACKUP_OUT_DIR: outDir, BACKUP_ENCRYPTION_PASSPHRASE: "test-strong-passphrase-2026" },
      encoding: "utf8"
    });
    assert.equal(okRun.status, 0, `backup_d1.sh failed: ${okRun.stderr}`);
    assert.match(okRun.stdout, /temp-DB restore drill passed/i);
    const files = fs.readdirSync(outDir);
    assert.ok(files.some((f) => f.endsWith(".sql.enc")), "Expected .sql.enc artifact");
    assert.ok(files.some((f) => f.endsWith(".sql.enc.sha256")), "Expected .sha256 sidecar");
    assert.equal(files.some((f) => f.endsWith(".sql")), false, "Plaintext .sql must NOT remain after encryption");

    // 3. Corrupt SQL MUST fail temp-SQLite restore drill
    const badSql = path.join(tmpDir, "bad.sql");
    fs.writeFileSync(badSql, "THIS IS NOT VALID SQL SYNTAX;;; DROP EVERYTHING;", "utf8");
    const badRun = spawnSync("bash", [BACKUP_SCRIPT, "dev", "--from-file", badSql], {
      env: { ...process.env, CI: "true", BACKUP_OUT_DIR: path.join(tmpDir, "bad_out"), BACKUP_ENCRYPTION_PASSPHRASE: "test-strong-passphrase-2026" },
      encoding: "utf8"
    });
    assert.notEqual(badRun.status, 0, "Corrupt SQL must fail temp-DB restore verification drill");
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("Item 1: deploy-worker.yml blocks existing dev DB migration without encrypted backup and uses .ci-deps/pangyi-android", () => {
  const wf = fs.readFileSync(DEPLOY_YML, "utf8");
  assert.ok(wf.includes("path: .ci-deps/pangyi-android"), "deploy-worker.yml must checkout Android into .ci-deps/pangyi-android");
  assert.ok(!wf.includes("inputs.apply_d1_schema && inputs.backup_before_migrate"), "existing dev DB migration must not be skippable via backup_before_migrate=false");
  assert.ok(wf.includes('DEV_DB_NEWLY_CREATED:-false}" = "true" ] && [ "${DEV_TABLE_COUNT}" = "0"'), "dev backup skip must require BOTH newly created AND confirmed empty DB");
  const persistDevIdx = wf.indexOf("Persist encrypted Dev D1 backup artifact");
  const migrateDevIdx = wf.indexOf("Apply safe additive D1 migration to dev database");
  assert.ok(persistDevIdx > 0 && migrateDevIdx > persistDevIdx, "Encrypted dev backup artifact must be persisted BEFORE migration");
});
