import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

if (!globalThis.crypto) globalThis.crypto = webcrypto;

import { handleRequest } from "../src/worker.mjs";
import { getStoreKitTestFixture } from "./helpers/apple_jws_fixture.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SCHEMA_PATH = path.resolve(__dirname, "../schema.sql");
const BUNDLE_ID = "com.russianhub.pangyi.ios";
const MONTHLY_ID = "com.russianhub.pangyi.ios.pro.monthly";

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

/**
 * Real isolated SQLite-backed D1 adapter using Python's built-in sqlite3 module
 * (works on Node 18 and Node 22 with full schema.sql PRIMARY KEY / FOREIGN KEY enforcement).
 */
function createIsolatedSqliteD1(dbPath, options = {}) {
  const runPy = (mode, sql, params = []) => {
    const script = `
import json, sqlite3, sys
payload = json.loads(sys.stdin.read())
conn = sqlite3.connect(payload["db"], timeout=10.0)
conn.row_factory = sqlite3.Row
conn.execute("PRAGMA foreign_keys = ON;")
if payload["mode"] == "exec":
    conn.executescript(payload["sql"])
    conn.commit()
    print(json.dumps({"ok": True}))
else:
    cur = conn.execute(payload["sql"], payload["params"])
    if payload["mode"] == "first":
        row = cur.fetchone()
        print(json.dumps({"row": dict(row) if row else None}))
    elif payload["mode"] == "all":
        rows = [dict(r) for r in cur.fetchall()]
        print(json.dumps({"results": rows}))
    else:
        conn.commit()
        print(json.dumps({"changes": cur.rowcount}))
conn.close()
`;
    const res = spawnSync("python3", ["-c", script], {
      input: JSON.stringify({ db: dbPath, mode, sql, params }),
      encoding: "utf8"
    });
    if (res.status !== 0) {
      throw new Error(`SQLite error: ${res.stderr || res.stdout}`);
    }
    return JSON.parse(res.stdout);
  };

  const schemaSql = fs.readFileSync(SCHEMA_PATH, "utf8");
  runPy("exec", schemaSql);

  const normalizeSql = (sql) => sql.replace(/\?(\d+)/g, (_, idx) => `?${idx}`);

  const db = {
    failNextEntitlementUpsert: false,
    async execRaw(sql) {
      return runPy("exec", sql);
    },
    prepare(sql) {
      const boundSql = normalizeSql(sql);
      let params = [];
      return {
        bind(...p) {
          params = p.map((v) => (v === undefined ? null : v));
          return this;
        },
        async first() {
          if (options.yieldBeforeQuery) await new Promise((r) => setTimeout(r, 1));
          const out = runPy("first", boundSql, params);
          return out.row;
        },
        async all() {
          if (options.yieldBeforeQuery) await new Promise((r) => setTimeout(r, 1));
          const out = runPy("all", boundSql, params);
          return { results: out.results };
        },
        async run() {
          if (options.yieldBeforeQuery) await new Promise((r) => setTimeout(r, 1));
          if (db.failNextEntitlementUpsert && boundSql.includes("INSERT INTO user_entitlements")) {
            db.failNextEntitlementUpsert = false;
            throw new Error("SIMULATED_D1_WRITE_FAILURE");
          }
          const out = runPy("run", boundSql, params);
          return { meta: { changes: out.changes } };
        }
      };
    }
  };
  return db;
}

function seedUsers(db) {
  const now = new Date().toISOString();
  const stmt = `
    INSERT INTO users (id, username, display_name, password_hash, password_salt, platform, created_at, updated_at)
    VALUES
      ('user_a', 'alice', 'Alice', 'h1', 's1', 'ios', '${now}', '${now}'),
      ('user_b', 'bob', 'Bob', 'h2', 's2', 'ios', '${now}', '${now}');
  `;
  return db.execRaw(stmt);
}

test("Item 1: Dual-account concurrent race on same original_transaction_id enforces atomic DB ownership and quarantines conflict", async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-billing-race-"));
  const dbPath = path.join(tmpDir, "test.sqlite");
  try {
    const db = createIsolatedSqliteD1(dbPath, { yieldBeforeQuery: true });
    await seedUsers(db);

    const fixture = await getStoreKitTestFixture();
    const secret = "concurrency-test-secret";
    const tokenA = await makeBearerToken("user_a", secret);
    const tokenB = await makeBearerToken("user_b", secret);
    const env = {
      ENVIRONMENT: "production",
      APPLE_ROOT_CA_SHA256: fixture.rootPin,
      AUTH_JWT_SECRET: secret,
      DB: db
    };

    const now = Date.now();
    const sharedOrigTx = "orig_race_1001";
    const jwsA = await fixture.signTransaction({
      productId: MONTHLY_ID,
      bundleId: BUNDLE_ID,
      transactionId: "tx_race_A_1",
      originalTransactionId: sharedOrigTx,
      environment: "Production",
      purchaseDate: now - 30_000,
      expiresDate: now + 30 * 86400_000
    });
    const jwsB = await fixture.signTransaction({
      productId: MONTHLY_ID,
      bundleId: BUNDLE_ID,
      transactionId: "tx_race_B_1",
      originalTransactionId: sharedOrigTx,
      environment: "Production",
      purchaseDate: now - 25_000,
      expiresDate: now + 30 * 86400_000
    });

    const sendSync = (token, txId, jws) =>
      handleRequest(
        new Request("https://api.test/v1/billing/ios/sync", {
          method: "POST",
          headers: {
            "content-type": "application/json",
            authorization: `Bearer ${token}`
          },
          body: JSON.stringify({
            productId: MONTHLY_ID,
            transactionId: txId,
            originalTransactionId: sharedOrigTx,
            bundleId: BUNDLE_ID,
            environment: "production",
            jwsRepresentation: jws
          })
        }),
        env
      );

    // Fire both accounts concurrently with interleaved async ticks
    const [resA, resB] = await Promise.all([
      sendSync(tokenA, "tx_race_A_1", jwsA),
      sendSync(tokenB, "tx_race_B_1", jwsB)
    ]);
    const bodyA = await resA.json();
    const bodyB = await resB.json();

    const statuses = [resA.status, resB.status].sort((a, b) => a - b);
    assert.deepEqual(statuses, [200, 409], `Expected one 200 and one 409, got A=${resA.status} B=${resB.status}`);

    const winnerId = resA.status === 200 ? "user_a" : "user_b";
    const loserId = resA.status === 200 ? "user_b" : "user_a";
    const loserBody = resA.status === 409 ? bodyA : bodyB;
    assert.equal(loserBody.error, "transaction_owned_by_another_account");
    assert.equal(loserBody.conflictQuarantined, true);

    // Final cross-table consistency assertions
    const chains = (await db.prepare("SELECT * FROM billing_subscription_chains").all()).results;
    const txs = (await db.prepare("SELECT * FROM entitlement_transactions").all()).results;
    const ents = (await db.prepare("SELECT * FROM user_entitlements").all()).results;
    const conflicts = (await db.prepare("SELECT * FROM billing_ownership_conflicts").all()).results;

    assert.equal(chains.length, 1);
    assert.equal(chains[0].owner_user_id, winnerId);
    assert.equal(txs.length, 1);
    assert.equal(txs[0].user_id, winnerId);
    assert.equal(ents.length, 1);
    assert.equal(ents[0].user_id, winnerId);
    assert.equal(ents[0].tier, "pro");
    assert.equal(conflicts.length, 1);
    assert.equal(conflicts[0].existing_owner_user_id, winnerId);
    assert.equal(conflicts[0].claiming_user_id, loserId);
    assert.equal(conflicts[0].status, "pending_review");
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("Item 1: Same-account renewal (new transaction_id) and idempotent replay succeed; failure rolls back cleanly", async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-billing-renew-"));
  const dbPath = path.join(tmpDir, "test.sqlite");
  try {
    const db = createIsolatedSqliteD1(dbPath);
    await seedUsers(db);

    const fixture = await getStoreKitTestFixture();
    const secret = "renewal-test-secret";
    const tokenA = await makeBearerToken("user_a", secret);
    const env = {
      ENVIRONMENT: "production",
      APPLE_ROOT_CA_SHA256: fixture.rootPin,
      AUTH_JWT_SECRET: secret,
      DB: db
    };

    const now = Date.now();
    const origTx = "orig_renew_2001";
    const post = async (txId, expMs) => {
      const jws = await fixture.signTransaction({
        productId: MONTHLY_ID,
        bundleId: BUNDLE_ID,
        transactionId: txId,
        originalTransactionId: origTx,
        environment: "Production",
        purchaseDate: now - 10_000,
        expiresDate: expMs
      });
      return handleRequest(
        new Request("https://api.test/v1/billing/ios/sync", {
          method: "POST",
          headers: {
            "content-type": "application/json",
            authorization: `Bearer ${tokenA}`
          },
          body: JSON.stringify({
            productId: MONTHLY_ID,
            transactionId: txId,
            originalTransactionId: origTx,
            bundleId: BUNDLE_ID,
            environment: "production",
            jwsRepresentation: jws
          })
        }),
        env
      );
    };

    // 1. Failure rollback: inject failure on entitlement upsert for first claim
    db.failNextEntitlementUpsert = true;
    const failRes = await post("tx_fail_1", now + 30 * 86400_000);
    assert.equal(failRes.status, 503);
    assert.equal((await db.prepare("SELECT COUNT(*) AS c FROM billing_subscription_chains").first()).c, 0);
    assert.equal((await db.prepare("SELECT COUNT(*) AS c FROM entitlement_transactions").first()).c, 0);
    assert.equal((await db.prepare("SELECT COUNT(*) AS c FROM user_entitlements").first()).c, 0);

    // 2. Retry succeeds after rollback
    const exp1 = now + 30 * 86400_000;
    const ok1 = await post("tx_ok_1", exp1);
    assert.equal(ok1.status, 200);

    // 3. Idempotent replay of exact same tx_ok_1 succeeds without duplicating
    const replay1 = await post("tx_ok_1", exp1);
    assert.equal(replay1.status, 200);
    assert.equal((await db.prepare("SELECT COUNT(*) AS c FROM entitlement_transactions").first()).c, 1);

    // 4. Same-account renewal with new transaction_id under same original_transaction_id succeeds
    const exp2 = now + 61 * 86400_000;
    const renew2 = await post("tx_ok_2", exp2);
    assert.equal(renew2.status, 200);

    const chain = await db.prepare("SELECT * FROM billing_subscription_chains WHERE original_transaction_id = ?1").bind(origTx).first();
    const ent = await db.prepare("SELECT * FROM user_entitlements WHERE user_id = 'user_a'").first();
    const txCount = (await db.prepare("SELECT COUNT(*) AS c FROM entitlement_transactions WHERE user_id = 'user_a'").first()).c;
    const conflictCount = (await db.prepare("SELECT COUNT(*) AS c FROM billing_ownership_conflicts").first()).c;

    assert.equal(chain.owner_user_id, "user_a");
    assert.equal(chain.latest_transaction_id, "tx_ok_2");
    assert.equal(ent.latest_transaction_id, "tx_ok_2");
    assert.equal(ent.expires_at, new Date(exp2).toISOString());
    assert.equal(txCount, 2);
    assert.equal(conflictCount, 0);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
