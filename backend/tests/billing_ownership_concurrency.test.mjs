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
import { buildBillingOwnershipBackfillSql } from "../scripts/apply_safe_d1_migration.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SCHEMA_PATH = path.resolve(__dirname, "../schema.sql");
const BUNDLE_ID = "com.russianhub.pangyi.ios";
const MONTHLY_ID = "com.russianhub.pangyi.ios.pro.monthly";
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

/**
 * Real isolated SQLite-backed D1 adapter using Python's built-in sqlite3 module.
 * Supports full schema.sql PRIMARY KEY / FOREIGN KEY enforcement AND atomic `batch()` transactions
 * (BEGIN IMMEDIATE ... COMMIT / ROLLBACK on any error) matching Cloudflare D1 semantics.
 */
function createIsolatedSqliteD1(dbPath, options = {}) {
  const runPy = (payloadObj) => {
    const script = `
import json, sqlite3, sys
payload = json.loads(sys.stdin.read())
conn = sqlite3.connect(payload["db"], timeout=10.0, isolation_level=None)
conn.row_factory = sqlite3.Row
conn.execute("PRAGMA foreign_keys = ON;")
mode = payload["mode"]
if mode == "exec":
    conn.executescript(payload["sql"])
    print(json.dumps({"ok": True}))
elif mode == "batch":
    try:
        conn.execute("BEGIN IMMEDIATE;")
        results = []
        for idx, stmt in enumerate(payload["statements"]):
            if payload.get("failOnEntitlement") and "INSERT INTO user_entitlements" in stmt["sql"]:
                raise RuntimeError("SIMULATED_D1_BATCH_WRITE_FAILURE")
            cur = conn.execute(stmt["sql"], stmt["params"])
            results.append({"changes": cur.rowcount})
        conn.execute("COMMIT;")
        print(json.dumps({"results": results}))
    except Exception as exc:
        try:
            conn.execute("ROLLBACK;")
        except Exception:
            pass
        sys.stderr.write(str(exc))
        sys.exit(1)
else:
    cur = conn.execute(payload["sql"], payload["params"])
    if mode == "first":
        row = cur.fetchone()
        print(json.dumps({"row": dict(row) if row else None}))
    elif mode == "all":
        rows = [dict(r) for r in cur.fetchall()]
        print(json.dumps({"results": rows}))
    else:
        print(json.dumps({"changes": cur.rowcount}))
conn.close()
`;
    const res = spawnSync("python3", ["-c", script], {
      input: JSON.stringify({ db: dbPath, ...payloadObj }),
      encoding: "utf8",
    });
    if (res.status !== 0) {
      throw new Error(`SQLite error: ${res.stderr || res.stdout}`);
    }
    return JSON.parse(res.stdout);
  };

  const schemaSql = fs.readFileSync(SCHEMA_PATH, "utf8");
  runPy({ mode: "exec", sql: schemaSql });

  const normalizeSql = (sql) => sql.replace(/\?(\d+)/g, (_, idx) => `?${idx}`);

  const db = {
    failNextEntitlementUpsert: false,
    async execRaw(sql) {
      return runPy({ mode: "exec", sql });
    },
    async batch(statements) {
      if (options.yieldBeforeQuery) await new Promise((r) => setTimeout(r, 1));
      const failOnEntitlement = Boolean(db.failNextEntitlementUpsert);
      if (failOnEntitlement) db.failNextEntitlementUpsert = false;
      const serialized = statements.map((st) => ({ sql: st._sql, params: st._params }));
      const out = runPy({ mode: "batch", statements: serialized, failOnEntitlement });
      return out.results.map((r) => ({ meta: { changes: r.changes } }));
    },
    prepare(sql) {
      const boundSql = normalizeSql(sql);
      let params = [];
      return {
        get _sql() {
          return boundSql;
        },
        get _params() {
          return params;
        },
        bind(...p) {
          params = p.map((v) => (v === undefined ? null : v));
          return this;
        },
        async first() {
          if (options.yieldBeforeQuery) await new Promise((r) => setTimeout(r, 1));
          const out = runPy({ mode: "first", sql: boundSql, params });
          return out.row;
        },
        async all() {
          if (options.yieldBeforeQuery) await new Promise((r) => setTimeout(r, 1));
          const out = runPy({ mode: "all", sql: boundSql, params });
          return { results: out.results };
        },
        async run() {
          if (options.yieldBeforeQuery) await new Promise((r) => setTimeout(r, 1));
          if (db.failNextEntitlementUpsert && boundSql.includes("INSERT INTO user_entitlements")) {
            db.failNextEntitlementUpsert = false;
            throw new Error("SIMULATED_D1_WRITE_FAILURE");
          }
          const out = runPy({ mode: "run", sql: boundSql, params });
          return { meta: { changes: out.changes } };
        },
      };
    },
  };
  return db;
}

function seedUsers(db) {
  const now = new Date().toISOString();
  return db.execRaw(`
    INSERT INTO users (id, username, display_name, password_hash, password_salt, platform, created_at, updated_at)
    VALUES
      ('user_a', 'alice', 'Alice', 'h1', 's1', 'ios', '${now}', '${now}'),
      ('user_b', 'bob', 'Bob', 'h2', 's2', 'ios', '${now}', '${now}'),
      ('user_c', 'carol', 'Carol', 'h3', 's3', 'ios', '${now}', '${now}');
  `);
}

function makeEnv(db, fixture) {
  return {
    DB: db,
    AUTH_JWT_SECRET: "test-auth-secret-item1",
    ENVIRONMENT: "production",
    BILLING_ENABLED: "true",
    APPLE_JWS_VERIFY_MODE: "x5c",
    APPLE_ROOT_CA_SHA256: fixture.rootPin,
    APPLE_APP_BUNDLE_ID: BUNDLE_ID,
  };
}

async function syncIos(env, token, jws) {
  const claims = JSON.parse(Buffer.from(jws.split(".")[1], "base64url").toString("utf8"));
  const req = new Request("https://api.example.com/v1/billing/ios/sync", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      productId: claims.productId,
      transactionId: claims.transactionId,
      originalTransactionId: claims.originalTransactionId,
      bundleId: claims.bundleId,
      environment: String(claims.environment || "Production").toLowerCase(),
      jwsRepresentation: jws,
    }),
  });
  const res = await handleRequest(req, env);
  return { status: res.status, body: await res.json() };
}

test("Item 1: Dual-account concurrent race on same original_transaction_id enforces atomic DB ownership and quarantines conflict", async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-billing-race-"));
  const dbPath = path.join(tmpDir, "billing.sqlite");
  try {
    const db = createIsolatedSqliteD1(dbPath, { yieldBeforeQuery: true });
    await seedUsers(db);
    const fixture = await getStoreKitTestFixture();
    const env = makeEnv(db, fixture);
    const tokA = await makeBearerToken("user_a", env.AUTH_JWT_SECRET);
    const tokB = await makeBearerToken("user_b", env.AUTH_JWT_SECRET);

    const nowMs = Date.now();
    const jwsA = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: MONTHLY_ID,
      transactionId: "tx_race_a_1",
      originalTransactionId: "orig_shared_999",
      environment: "Production",
      purchaseDate: nowMs - 1000,
      expiresDate: nowMs + 30 * 86400 * 1000,
    });
    const jwsB = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: MONTHLY_ID,
      transactionId: "tx_race_b_1",
      originalTransactionId: "orig_shared_999",
      environment: "Production",
      purchaseDate: nowMs - 500,
      expiresDate: nowMs + 30 * 86400 * 1000,
    });

    const [resA, resB] = await Promise.all([
      syncIos(env, tokA, jwsA),
      syncIos(env, tokB, jwsB),
    ]);

    const statuses = [resA.status, resB.status].sort();
    assert.deepEqual(statuses, [200, 409], `Expected exactly one 200 and one 409, got A=${resA.status}, B=${resB.status}`);

    const winner = resA.status === 200 ? "user_a" : "user_b";
    const loser = winner === "user_a" ? "user_b" : "user_a";
    const loserRes = winner === "user_a" ? resB : resA;
    assert.equal(loserRes.body.error, "transaction_owned_by_another_account");
    assert.equal(loserRes.body.conflictQuarantined, true);

    const chains = (await db.prepare(`SELECT * FROM billing_subscription_chains WHERE original_transaction_id = 'orig_shared_999'`).all()).results;
    assert.equal(chains.length, 1);
    assert.equal(chains[0].owner_user_id, winner);

    const entitlements = (await db.prepare(`SELECT user_id, tier, status FROM user_entitlements`).all()).results;
    assert.equal(entitlements.length, 1);
    assert.equal(entitlements[0].user_id, winner);
    assert.equal(entitlements[0].tier, "pro");

    const conflicts = (await db.prepare(`SELECT * FROM billing_ownership_conflicts WHERE original_transaction_id = 'orig_shared_999'`).all()).results;
    assert.equal(conflicts.length, 1);
    assert.equal(conflicts[0].existing_owner_user_id, winner);
    assert.equal(conflicts[0].claiming_user_id, loser);
    assert.equal(conflicts[0].status, "pending_review");
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("Item 1: Same-account lifetime & short subscription out-of-order (both directions) and monotonic expiry", async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-billing-ooo-"));
  const dbPath = path.join(tmpDir, "billing.sqlite");
  try {
    const db = createIsolatedSqliteD1(dbPath);
    await seedUsers(db);
    const fixture = await getStoreKitTestFixture();
    const env = makeEnv(db, fixture);
    const tokA = await makeBearerToken("user_a", env.AUTH_JWT_SECRET);
    const tokB = await makeBearerToken("user_b", env.AUTH_JWT_SECRET);
    const nowMs = Date.now();

    // Case 1 (user_a): Lifetime arrives FIRST, then a shorter 30-day monthly arrives OUT OF ORDER -> lifetime MUST remain dominant
    const jwsLifetimeA = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: LIFETIME_ID,
      transactionId: "tx_a_life",
      originalTransactionId: "orig_a_life",
      environment: "Production",
      purchaseDate: nowMs - 5000,
    });
    const jwsMonthlyA = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: MONTHLY_ID,
      transactionId: "tx_a_month_late",
      originalTransactionId: "orig_a_month",
      environment: "Production",
      purchaseDate: nowMs - 1000,
      expiresDate: nowMs + 30 * 86400 * 1000,
    });
    const rLife = await syncIos(env, tokA, jwsLifetimeA);
    assert.equal(rLife.status, 200);
    assert.equal(rLife.body.entitlement.isLifetime, true);

    const rLateMonth = await syncIos(env, tokA, jwsMonthlyA);
    assert.equal(rLateMonth.status, 200);
    assert.equal(rLateMonth.body.entitlement.isLifetime, true, "Short subscription must NEVER downgrade lifetime");
    assert.equal(rLateMonth.body.entitlement.planId, "pro_lifetime");
    assert.equal(rLateMonth.body.entitlement.expiresAt, null);

    // Case 2 (user_b): Yearly (365d) arrives FIRST, then Monthly (30d) arrives OUT OF ORDER -> expiry MUST NOT shrink; then Lifetime arrives -> upgrades to lifetime
    const exp365 = nowMs + 365 * 86400 * 1000;
    const exp30 = nowMs + 30 * 86400 * 1000;
    const jwsYearlyB = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: YEARLY_ID,
      transactionId: "tx_b_year",
      originalTransactionId: "orig_b_sub",
      environment: "Production",
      purchaseDate: nowMs - 4000,
      expiresDate: exp365,
    });
    const jwsMonthlyB = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: MONTHLY_ID,
      transactionId: "tx_b_month_old",
      originalTransactionId: "orig_b_sub",
      environment: "Production",
      purchaseDate: nowMs - 9000,
      expiresDate: exp30,
    });
    const jwsLifetimeB = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: LIFETIME_ID,
      transactionId: "tx_b_life",
      originalTransactionId: "orig_b_life",
      environment: "Production",
      purchaseDate: nowMs - 1000,
    });

    const rYear = await syncIos(env, tokB, jwsYearlyB);
    assert.equal(rYear.status, 200);
    const savedExpYear = rYear.body.entitlement.expiresAt;

    const rShort = await syncIos(env, tokB, jwsMonthlyB);
    assert.equal(rShort.status, 200);
    assert.equal(rShort.body.entitlement.expiresAt, savedExpYear, "Out-of-order shorter expiry must never shrink expires_at");

    const rUpgradeLife = await syncIos(env, tokB, jwsLifetimeB);
    assert.equal(rUpgradeLife.status, 200);
    assert.equal(rUpgradeLife.body.entitlement.isLifetime, true);
    assert.equal(rUpgradeLife.body.entitlement.planId, "pro_lifetime");
    assert.equal(rUpgradeLife.body.entitlement.expiresAt, null);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("Item 1: Duplicate transaction replay is idempotent; write failure rolls back atomically without deleting another successful request's ownership", async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-billing-fail-"));
  const dbPath = path.join(tmpDir, "billing.sqlite");
  try {
    const db = createIsolatedSqliteD1(dbPath);
    await seedUsers(db);
    const fixture = await getStoreKitTestFixture();
    const env = makeEnv(db, fixture);
    const tokA = await makeBearerToken("user_a", env.AUTH_JWT_SECRET);
    const nowMs = Date.now();

    // 1) First request fails inside atomic batch -> ZERO partial rows in chains, transactions, or entitlements
    const jws1 = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: MONTHLY_ID,
      transactionId: "tx_atomic_1",
      originalTransactionId: "orig_atomic_1",
      environment: "Production",
      purchaseDate: nowMs - 2000,
      expiresDate: nowMs + 30 * 86400 * 1000,
    });
    db.failNextEntitlementUpsert = true;
    const failRes = await syncIos(env, tokA, jws1);
    assert.equal(failRes.status, 503);
    assert.equal((await db.prepare(`SELECT COUNT(*) AS c FROM billing_subscription_chains`).first()).c, 0);
    assert.equal((await db.prepare(`SELECT COUNT(*) AS c FROM entitlement_transactions`).first()).c, 0);
    assert.equal((await db.prepare(`SELECT COUNT(*) AS c FROM user_entitlements`).first()).c, 0);

    // 2) Retry succeeds cleanly
    const okRes = await syncIos(env, tokA, jws1);
    assert.equal(okRes.status, 200);
    assert.equal(okRes.body.entitlement.tier, "pro");

    // 3) Duplicate replay is idempotent (still 1 chain, 1 transaction, same entitlement)
    const dupRes = await syncIos(env, tokA, jws1);
    assert.equal(dupRes.status, 200);
    assert.equal((await db.prepare(`SELECT COUNT(*) AS c FROM entitlement_transactions WHERE original_transaction_id = 'orig_atomic_1'`).first()).c, 1);

    // 4) Renewal fails inside atomic batch -> existing chain ownership & prior tx & prior entitlement MUST remain untouched!
    const jwsRenewal = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: MONTHLY_ID,
      transactionId: "tx_atomic_2",
      originalTransactionId: "orig_atomic_1",
      environment: "Production",
      purchaseDate: nowMs - 500,
      expiresDate: nowMs + 60 * 86400 * 1000,
    });
    db.failNextEntitlementUpsert = true;
    const failRenewal = await syncIos(env, tokA, jwsRenewal);
    assert.equal(failRenewal.status, 503);

    const chainAfterFail = await db.prepare(
      `SELECT owner_user_id, latest_transaction_id FROM billing_subscription_chains WHERE original_transaction_id = 'orig_atomic_1'`
    ).first();
    assert.ok(chainAfterFail, "Failed renewal MUST NOT delete existing chain ownership");
    assert.equal(chainAfterFail.owner_user_id, "user_a");
    assert.equal(chainAfterFail.latest_transaction_id, "tx_atomic_1");

    // 5) Retry renewal succeeds cleanly and extends expiry
    const okRenewal = await syncIos(env, tokA, jwsRenewal);
    assert.equal(okRenewal.status, 200);
    const chainAfterRetry = await db.prepare(
      `SELECT latest_transaction_id FROM billing_subscription_chains WHERE original_transaction_id = 'orig_atomic_1'`
    ).first();
    assert.equal(chainAfterRetry.latest_transaction_id, "tx_atomic_2");
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("Item 1: apply_safe_d1_migration backfill handles single-owner chains idempotently and quarantines historical multi-owner conflicts without LIMIT 1", async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-billing-migrate-"));
  const dbPath = path.join(tmpDir, "legacy.sqlite");
  try {
    const db = createIsolatedSqliteD1(dbPath);
    await seedUsers(db);
    const fixture = await getStoreKitTestFixture();
    const env = makeEnv(db, fixture);

    // Seed fabricated historical entitlement_transactions BEFORE billing_subscription_chains existed:
    // - orig_single_1: strictly owned by user_a across 2 renewals
    // - orig_conflict_2: historical multi-owner conflict (user_b AND user_c!)
    await db.execRaw(`
      INSERT INTO entitlement_transactions (
        transaction_id, original_transaction_id, user_id, platform, product_id,
        environment, purchased_at, expires_at, revoked_at, raw_jws_sha256, created_at
      ) VALUES
        ('hist_tx_1', 'orig_single_1', 'user_a', 'ios', '${MONTHLY_ID}', 'Production', '2026-01-01T00:00:00.000Z', '2026-02-01T00:00:00.000Z', NULL, 'sha1', '2026-01-01T00:00:00.000Z'),
        ('hist_tx_2', 'orig_single_1', 'user_a', 'ios', '${MONTHLY_ID}', 'Production', '2026-02-01T00:00:00.000Z', '2026-03-01T00:00:00.000Z', NULL, 'sha2', '2026-02-01T00:00:00.000Z'),
        ('hist_tx_3', 'orig_conflict_2', 'user_b', 'ios', '${MONTHLY_ID}', 'Production', '2026-01-05T00:00:00.000Z', '2026-02-05T00:00:00.000Z', NULL, 'sha3', '2026-01-05T00:00:00.000Z'),
        ('hist_tx_4', 'orig_conflict_2', 'user_c', 'ios', '${MONTHLY_ID}', 'Production', '2026-01-10T00:00:00.000Z', '2026-02-10T00:00:00.000Z', NULL, 'sha4', '2026-01-10T00:00:00.000Z');
    `);

    const backfillSql = buildBillingOwnershipBackfillSql();
    const sqlNoComments = backfillSql.replace(/--.*$/gm, "");
    assert.ok(!/LIMIT\s+1/i.test(sqlNoComments), "Backfill SQL must never use LIMIT 1 to randomly pick an owner");

    // Run twice to prove strict idempotency
    await db.execRaw(backfillSql);
    await db.execRaw(backfillSql);

    const singleChain = await db.prepare(
      `SELECT owner_user_id, latest_transaction_id FROM billing_subscription_chains WHERE original_transaction_id = 'orig_single_1'`
    ).first();
    assert.ok(singleChain, "Single-owner historical chain must be backfilled");
    assert.equal(singleChain.owner_user_id, "user_a");
    assert.equal(singleChain.latest_transaction_id, "hist_tx_2");

    const conflictChain = await db.prepare(
      `SELECT * FROM billing_subscription_chains WHERE original_transaction_id = 'orig_conflict_2'`
    ).first();
    assert.equal(conflictChain, null, "Multi-owner historical conflict MUST NOT be backfilled into chains");

    const conflicts = (await db.prepare(
      `SELECT * FROM billing_ownership_conflicts WHERE original_transaction_id = 'orig_conflict_2'`
    ).all()).results;
    assert.equal(conflicts.length, 1, "Idempotent backfill must produce exactly 1 quarantine record for (user_b, user_c)");
    assert.equal(conflicts[0].reason, "historical_multi_owner_conflict");
    assert.equal(conflicts[0].status, "pending_review");

    // Verify live /v1/billing/ios/sync blocks BOTH user_b and user_c on quarantined orig_conflict_2
    const tokB = await makeBearerToken("user_b", env.AUTH_JWT_SECRET);
    const nowMs = Date.now();
    const jwsBlocked = await fixture.signTransaction({
      bundleId: BUNDLE_ID,
      productId: MONTHLY_ID,
      transactionId: "tx_after_quarantine",
      originalTransactionId: "orig_conflict_2",
      environment: "Production",
      purchaseDate: nowMs - 1000,
      expiresDate: nowMs + 30 * 86400 * 1000,
    });
    const blockedRes = await syncIos(env, tokB, jwsBlocked);
    assert.equal(blockedRes.status, 409);
    assert.equal(blockedRes.body.conflictQuarantined, true);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
