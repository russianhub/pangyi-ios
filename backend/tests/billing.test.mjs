import test from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { handleRequest } from "../src/worker.mjs";
import { auditAndMigrateSqlite } from "../scripts/check_db_compat.mjs";
import { getStoreKitTestFixture } from "./helpers/apple_jws_fixture.mjs";

function createD1Adapter(db) {
  return {
    prepare(sql) {
      return {
        _params: [],
        bind(...params) {
          this._params = params;
          return this;
        },
        async first() {
          const stmt = db.prepare(sql);
          return stmt.get(...this._params) || null;
        },
        async all() {
          const stmt = db.prepare(sql);
          return { results: stmt.all(...this._params) };
        },
        async run() {
          const stmt = db.prepare(sql);
          const info = stmt.run(...this._params);
          return { meta: { changes: Number(info.changes || 0) } };
        }
      };
    }
  };
}

function makeTestEnv(extra = {}) {
  const sqlite = new DatabaseSync(":memory:");
  sqlite.exec(readFileSync("backend/schema.sql", "utf8"));
  return {
    sqlite,
    env: {
      ENVIRONMENT: "test",
      TRANSLATE_ENABLED: "true",
      REQUIRE_CLIENT_SIGNATURE: "false",
      AUTH_JWT_SECRET: "test-jwt-secret-billing",
      BILLING_ADMIN_SECRET: "admin-secret-999",
      FREE_DAILY_TRANSLATE_LIMIT: "2",
      PRO_DAILY_TRANSLATE_LIMIT: "5",
      DB: createD1Adapter(sqlite),
      translateProvider: async (text) => `RU:${text}`,
      ...extra
    }
  };
}

async function registerUser(env, username, platform = "android") {
  const res = await handleRequest(
    new Request("https://api.test/v1/auth/register", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username, password: "Password123!", displayName: username, platform })
    }),
    env
  );
  assert.equal(res.status, 200);
  return res.json();
}

test("Billing catalog exposes 3 iOS SKUs, Android redeem plans, quotas and legal URLs", async () => {
  const { env } = makeTestEnv();
  const res = await handleRequest(new Request("https://api.test/v1/billing/catalog", { method: "GET" }), env);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.iosProducts.length, 3);
  assert.ok(body.iosProducts.some((p) => p.productId === "com.russianhub.pangyi.ios.pro.yearly"));
  assert.ok(body.iosProducts.some((p) => p.productId === "com.russianhub.pangyi.ios.pro.lifetime" && p.isLifetime));
  assert.ok(body.redeemPlans.some((p) => p.planId === "pro_365d"));
  assert.equal(body.quotas.freeDailyTranslate, 2);
  assert.equal(body.quotas.proDailyTranslate, 5);
  assert.ok(body.legalLinks.privacyPolicy.startsWith("https://"));
});

test("Redeem code lifecycle: admin generate -> Android redeem -> stacks duration -> iOS sees same Pro -> rejects reuse", async () => {
  const { env } = makeTestEnv();
  const { token } = await registerUser(env, "alex_cn", "android");

  // Default user is free
  let entRes = await handleRequest(
    new Request("https://api.test/v1/billing/entitlement", {
      method: "GET",
      headers: { Authorization: `Bearer ${token}` }
    }),
    env
  );
  assert.equal(entRes.status, 200);
  let ent = await entRes.json();
  assert.equal(ent.tier, "free");
  assert.equal(ent.isPro, false);
  assert.equal(ent.quota.translateLimit, 2);

  // Reject unauthenticated admin code generation
  const badAdmin = await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes/generate", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-billing-admin-secret": "wrong" },
      body: JSON.stringify({ planId: "pro_30d", count: 2 })
    }),
    env
  );
  assert.equal(badAdmin.status, 401);

  // Generate 2 monthly codes + 1 lifetime code
  const genMonth = await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes/generate", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-billing-admin-secret": "admin-secret-999" },
      body: JSON.stringify({ planId: "pro_30d", count: 2, batchName: "test_batch" })
    }),
    env
  );
  assert.equal(genMonth.status, 200);
  const { codes: monthCodes } = await genMonth.json();
  assert.equal(monthCodes.length, 2);
  assert.match(monthCodes[0], /^PY-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$/);

  // Redeem first code (case-insensitive & hyphen-stripped)
  const r1 = await handleRequest(
    new Request("https://api.test/v1/billing/redeem", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: JSON.stringify({ code: monthCodes[0].toLowerCase().replace(/-/g, ""), platform: "android" })
    }),
    env
  );
  assert.equal(r1.status, 200);
  const r1Body = await r1.json();
  assert.equal(r1Body.ok, true);
  assert.equal(r1Body.entitlement.isPro, true);
  assert.equal(r1Body.entitlement.source, "redeem_code");
  assert.equal(r1Body.entitlement.quota.translateLimit, 5);
  const firstExpiry = Date.parse(r1Body.entitlement.expiresAt);

  // Re-using same code fails with 409
  const dup = await handleRequest(
    new Request("https://api.test/v1/billing/redeem", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: JSON.stringify({ code: monthCodes[0], platform: "android" })
    }),
    env
  );
  assert.equal(dup.status, 409);

  // Redeeming second 30d code stacks +30 days on top of firstExpiry
  const r2 = await handleRequest(
    new Request("https://api.test/v1/billing/redeem", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: JSON.stringify({ code: monthCodes[1], platform: "android" })
    }),
    env
  );
  assert.equal(r2.status, 200);
  const r2Body = await r2.json();
  const stackedExpiry = Date.parse(r2Body.entitlement.expiresAt);
  const diffDays = (stackedExpiry - firstExpiry) / 86400_000;
  assert.ok(diffDays >= 29.9 && diffDays <= 30.1, `Expected +30 days stacking, got ${diffDays}`);

  // Same user logging in on iOS immediately inherits Pro entitlement
  const iosLogin = await handleRequest(
    new Request("https://api.test/v1/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username: "alex_cn", password: "Password123!", platform: "ios" })
    }),
    env
  );
  assert.equal(iosLogin.status, 200);
  const { token: iosToken } = await iosLogin.json();
  entRes = await handleRequest(
    new Request("https://api.test/v1/billing/entitlement", {
      method: "GET",
      headers: { Authorization: `Bearer ${iosToken}` }
    }),
    env
  );
  ent = await entRes.json();
  assert.equal(ent.isPro, true);
  assert.equal(ent.tier, "pro");
});

test("iOS StoreKit 2 sync grants cross-platform Pro, blocks cross-account hijacking, and preserves lifetime", async () => {
  const fixture = await getStoreKitTestFixture();
  const { env } = makeTestEnv({ APPLE_ROOT_CA_SHA256: fixture.rootPin });
  const userA = await registerUser(env, "ios_buyer", "ios");
  const userB = await registerUser(env, "other_user", "ios");

  const nowMs = Date.now();
  const lifetimeJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.lifetime",
    transactionId: "2000000123456789",
    originalTransactionId: "2000000123456789",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Sandbox",
    purchaseDate: nowMs
  });
  const payload = {
    productId: "com.russianhub.pangyi.ios.pro.lifetime",
    transactionId: "2000000123456789",
    originalTransactionId: "2000000123456789",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "sandbox",
    purchasedAt: new Date(nowMs).toISOString(),
    jwsRepresentation: lifetimeJws
  };

  const syncA = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userA.token}` },
      body: JSON.stringify(payload)
    }),
    env
  );
  assert.equal(syncA.status, 200);
  const syncABody = await syncA.json();
  assert.equal(syncABody.entitlement.isPro, true);
  assert.equal(syncABody.entitlement.isLifetime, true);
  assert.equal(syncABody.entitlement.planId, "pro_lifetime");

  // Another user trying to claim the same StoreKit transaction gets 409
  const hijack = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userB.token}` },
      body: JSON.stringify(payload)
    }),
    env
  );
  assert.equal(hijack.status, 409);

  // Syncing a shorter monthly subscription for userA must NOT downgrade lifetime
  const monthlyExpMs = nowMs + 86400_000;
  const monthlyJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.monthly",
    transactionId: "2000000999999999",
    originalTransactionId: "2000000999999999",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Sandbox",
    purchaseDate: nowMs,
    expiresDate: monthlyExpMs
  });
  const downgradeAttempt = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userA.token}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.monthly",
        transactionId: "2000000999999999",
        originalTransactionId: "2000000999999999",
        bundleId: "com.russianhub.pangyi.ios",
        expiresAt: new Date(monthlyExpMs).toISOString(),
        jwsRepresentation: monthlyJws
      })
    }),
    env
  );
  assert.equal(downgradeAttempt.status, 200);
  const after = await downgradeAttempt.json();
  assert.equal(after.entitlement.isLifetime, true);
});

test("Tiered /v1/translate enforces Free quota (2/day), then expands immediately to Pro (5/day) after upgrade", async () => {
  const fixture = await getStoreKitTestFixture();
  const { env } = makeTestEnv({ APPLE_ROOT_CA_SHA256: fixture.rootPin });
  const { token } = await registerUser(env, "translator_u1", "ios");

  async function callTranslate() {
    return handleRequest(
      new Request("https://api.test/v1/translate", {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
        body: JSON.stringify({ text: "你好", source: "zh-Hans", target: "ru" })
      }),
      env
    );
  }

  // Calls 1 & 2 succeed for Free user
  const t1 = await callTranslate();
  assert.equal(t1.status, 200);
  const b1 = await t1.json();
  assert.equal(b1.quota.tier, "free");
  assert.equal(b1.quota.remaining, 1);

  const t2 = await callTranslate();
  assert.equal(t2.status, 200);

  // Call 3 hits Free personal quota -> 429 upgradeRequired: true
  const t3 = await callTranslate();
  assert.equal(t3.status, 429);
  const b3 = await t3.json();
  assert.equal(b3.error, "user_quota_exceeded");
  assert.equal(b3.upgradeRequired, true);

  // Upgrade to Pro via signed StoreKit 2 JWS sync -> Calls 3, 4, 5 succeed immediately!
  const upgradeJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_upgrade_1",
    originalTransactionId: "tx_upgrade_1",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Sandbox",
    purchaseDate: Date.now(),
    expiresDate: Date.now() + 365 * 86400_000
  });
  const upgradeRes = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.yearly",
        transactionId: "tx_upgrade_1",
        bundleId: "com.russianhub.pangyi.ios",
        jwsRepresentation: upgradeJws
      })
    }),
    env
  );
  assert.equal(upgradeRes.status, 200);

  const t4 = await callTranslate();
  assert.equal(t4.status, 200);
  const b4 = await t4.json();
  assert.equal(b4.quota.tier, "pro");
  assert.equal(b4.quota.limit, 5);
  assert.equal(b4.quota.used, 3);
});

test("Legacy database without billing tables migrates cleanly via check_db_compat", () => {
  const db = new DatabaseSync(":memory:");
  db.exec(`
    CREATE TABLE users (
      id TEXT PRIMARY KEY,
      username TEXT NOT NULL UNIQUE,
      display_name TEXT NOT NULL,
      password_hash TEXT NOT NULL,
      password_salt TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
  `);
  const before = auditAndMigrateSqlite(db, { apply: false });
  assert.equal(before.compatible, false);
  assert.ok(before.missingTables.includes("user_entitlements"));
  assert.ok(before.missingTables.includes("redeem_codes"));

  auditAndMigrateSqlite(db, { apply: true });
  const after = auditAndMigrateSqlite(db, { apply: false });
  assert.equal(after.compatible, true);
});

test("Admin /v1/billing/admin/stats returns live KPIs and /v1/billing/admin/codes/revoke blocks redeemed codes", async () => {
  const { env } = makeTestEnv();
  const { token: user1Token } = await registerUser(env, "kpi_u1", "ios");
  const { token: user2Token } = await registerUser(env, "kpi_u2", "android");

  // Unauthenticated stats check -> 401
  const unauthRes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/stats", { method: "GET" }),
    env
  );
  assert.equal(unauthRes.status, 401);

  // Issue 3 codes in batch "revoke_batch_1"
  const genRes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes/generate", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-billing-admin-secret": env.BILLING_ADMIN_SECRET
      },
      body: JSON.stringify({ planId: "pro_365d", count: 3, batchName: "revoke_batch_1" })
    }),
    env
  );
  assert.equal(genRes.status, 200);
  const { codes } = await genRes.json();
  assert.equal(codes.length, 3);

  // User 1 redeems code[0], then translates once
  const red1 = await handleRequest(
    new Request("https://api.test/v1/billing/redeem", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${user1Token}` },
      body: JSON.stringify({ code: codes[0], platform: "android" })
    }),
    env
  );
  assert.equal(red1.status, 200);

  await handleRequest(
    new Request("https://api.test/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${user1Token}` },
      body: JSON.stringify({ text: "привет", source: "ru", target: "zh-Hans" })
    }),
    env
  );

  // Revoke single code[1] -> user2 trying to redeem it gets 410 redeem_code_revoked
  const revSingle = await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes/revoke", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-billing-admin-secret": env.BILLING_ADMIN_SECRET
      },
      body: JSON.stringify({ code: codes[1] })
    }),
    env
  );
  assert.equal(revSingle.status, 200);
  const revSingleBody = await revSingle.json();
  assert.equal(revSingleBody.revokedCount, 1);

  const redRevoked = await handleRequest(
    new Request("https://api.test/v1/billing/redeem", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${user2Token}` },
      body: JSON.stringify({ code: codes[1], platform: "android" })
    }),
    env
  );
  assert.equal(redRevoked.status, 410);
  assert.equal((await redRevoked.json()).error, "redeem_code_revoked");

  // Revoke remaining batch -> revokes codes[0] and codes[2] (2 remaining unrevoked)
  const revBatch = await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes/revoke", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-billing-admin-secret": env.BILLING_ADMIN_SECRET
      },
      body: JSON.stringify({ batchName: "revoke_batch_1" })
    }),
    env
  );
  assert.equal(revBatch.status, 200);
  assert.equal((await revBatch.json()).revokedCount, 2);

  // Fetch live KPI stats
  const statsRes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/stats", {
      method: "GET",
      headers: { "x-billing-admin-secret": env.BILLING_ADMIN_SECRET }
    }),
    env
  );
  assert.equal(statsRes.status, 200);
  const stats = await statsRes.json();
  assert.equal(stats.users.total, 2);
  assert.equal(stats.users.activePro, 1);
  assert.equal(stats.users.freeUsers, 1);
  assert.equal(stats.users.proBySource.redeemCode, 1);
  assert.equal(stats.redeemCodes.totalCodes, 3);
  assert.equal(stats.redeemCodes.revokedCodes, 3);
  assert.equal(stats.redeemCodes.totalRedeemed, 1);
  assert.equal(stats.todayTranslate.globalCalls, 1);
  assert.equal(stats.todayTranslate.authenticatedUsers, 1);
});

test("Arena & Score leaderboards expose isPro and pro_express badge exclusively for active Pro learners", async () => {
  const fixture = await getStoreKitTestFixture();
  const { env } = makeTestEnv({ APPLE_ROOT_CA_SHA256: fixture.rootPin });
  const { token: proToken } = await registerUser(env, "arena_pro_1", "ios");
  const { token: freeToken } = await registerUser(env, "arena_free_1", "android");

  // Opt both users into public leaderboard
  for (const tk of [proToken, freeToken]) {
    const pub = await handleRequest(
      new Request("https://api.test/v1/privacy/leaderboard", {
        method: "PATCH",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${tk}` },
        body: JSON.stringify({ leaderboardPublic: true })
      }),
      env
    );
    assert.equal(pub.status, 200);
  }

  // Upgrade proToken via signed StoreKit 2 lifetime JWS sync
  const arenaJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.lifetime",
    transactionId: "tx_arena_badge_1",
    originalTransactionId: "tx_arena_badge_1",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Sandbox",
    purchaseDate: Date.now()
  });
  const syncRes = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${proToken}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.lifetime",
        transactionId: "tx_arena_badge_1",
        bundleId: "com.russianhub.pangyi.ios",
        jwsRepresentation: arenaJws
      })
    }),
    env
  );
  assert.equal(syncRes.status, 200);

  // Check /v1/arena/leaderboard
  const arenaRes = await handleRequest(
    new Request("https://api.test/v1/arena/leaderboard?scope=today", {
      method: "GET",
      headers: { Authorization: `Bearer ${proToken}` }
    }),
    env
  );
  assert.equal(arenaRes.status, 200);
  const arena = await arenaRes.json();
  const proEntry = arena.entries.find((e) => e.displayName === "arena_pro_1");
  const freeEntry = arena.entries.find((e) => e.displayName === "arena_free_1");
  assert.equal(proEntry?.isPro, true);
  assert.ok(proEntry?.badges?.includes("pro_express"));
  assert.equal(freeEntry?.isPro, false);
  assert.ok(!freeEntry?.badges?.includes("pro_express"));

  // Check /v1/leaderboard/top
  const topRes = await handleRequest(
    new Request("https://api.test/v1/leaderboard/top", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${proToken}` },
      body: JSON.stringify({ limit: 20 })
    }),
    env
  );
  assert.equal(topRes.status, 200);
  const top = await topRes.json();
  const proTop = top.entries.find((e) => e.displayName === "arena_pro_1");
  const freeTop = top.entries.find((e) => e.displayName === "arena_free_1");
  assert.equal(proTop?.isPro, true);
  assert.equal(top.myRank?.isPro, true);
  assert.equal(freeTop?.isPro, false);
});

test("Zero-Neuron translation cache serves repeated phrases without consuming Workers AI or global daily breaker", async () => {
  const { env } = makeTestEnv();
  let aiCalls = 0;
  env.TRANSLATE_CACHE_ENABLED = "true";
  env.DAILY_TRANSLATE_LIMIT = "1";
  env.translateProvider = async (text) => {
    aiCalls += 1;
    return `RU:${text}`;
  };
  const { token } = await registerUser(env, "cache_u1", "ios");

  // 1st call: MISS -> calls provider once, consumes global quota 1/1
  const r1 = await handleRequest(
    new Request("https://api.test/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: JSON.stringify({ text: "你好，请问地铁站在哪里？", source: "zh-Hans", target: "ru" })
    }),
    env
  );
  assert.equal(r1.status, 200);
  assert.equal(r1.headers.get("X-Pangyi-Translate-Cache"), "MISS");
  const j1 = await r1.json();
  assert.equal(j1.cached, false);
  assert.equal(j1.translation, "RU:你好，请问地铁站在哪里？");
  assert.equal(aiCalls, 1);

  // 2nd call with same text (even though global DAILY_TRANSLATE_LIMIT=1 is full!): HIT -> 0 AI calls!
  const r2 = await handleRequest(
    new Request("https://api.test/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: JSON.stringify({ text: "你好，请问地铁站在哪里？", source: "zh-Hans", target: "ru" })
    }),
    env
  );
  assert.equal(r2.status, 200);
  assert.equal(r2.headers.get("X-Pangyi-Translate-Cache"), "HIT");
  const j2 = await r2.json();
  assert.equal(j2.cached, true);
  assert.equal(j2.translation, "RU:你好，请问地铁站在哪里？");
  assert.equal(aiCalls, 1);

  // Clear in-memory LRU to verify Tier-2 D1 cache hit across isolates!
  env._memoryTranslationCache.clear();
  const { token: u2Token } = await registerUser(env, "cache_u2", "android");
  const r3 = await handleRequest(
    new Request("https://api.test/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${u2Token}` },
      body: JSON.stringify({ text: "你好，请问地铁站在哪里？", source: "zh-Hans", target: "ru" })
    }),
    env
  );
  assert.equal(r3.status, 200);
  assert.equal(r3.headers.get("X-Pangyi-Translate-Cache"), "HIT");
  assert.equal(aiCalls, 1);

  // Verify admin/stats reports cache entries & savedAiCalls
  const statsRes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/stats", {
      method: "GET",
      headers: { "x-billing-admin-secret": env.BILLING_ADMIN_SECRET }
    }),
    env
  );
  const stats = await statsRes.json();
  assert.equal(stats.translationCache.cachedEntries, 1);
  assert.equal(stats.translationCache.totalHits, 3);
  assert.equal(stats.translationCache.savedAiCalls, 2);
});

test("Admin /v1/billing/admin/codes filters batches without leaking hashes and /v1/billing/admin/grant stacks Pro & logs audit tx", async () => {
  const { env, sqlite } = makeTestEnv();
  const kol = await registerUser(env, "kol_russian_01", "android");

  // 1. Fail-closed auth check
  const unauthCodes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes", { method: "GET" }),
    env
  );
  assert.equal(unauthCodes.status, 401);

  const unauthGrant = await handleRequest(
    new Request("https://api.test/v1/billing/admin/grant", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username: "kol_russian_01", planId: "pro_30d" })
    }),
    env
  );
  assert.equal(unauthGrant.status, 401);

  // 2. Generate 2 batches, redeem 1 code, revoke 1 code
  const g1 = await (await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes/generate", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-billing-admin-secret": env.BILLING_ADMIN_SECRET },
      body: JSON.stringify({ planId: "pro_30d", count: 2, batchName: "xhs_seed_1" })
    }),
    env
  )).json();

  await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes/generate", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-billing-admin-secret": env.BILLING_ADMIN_SECRET },
      body: JSON.stringify({ planId: "pro_365d", count: 1, batchName: "tb_batch_2" })
    }),
    env
  );

  await handleRequest(
    new Request("https://api.test/v1/billing/redeem", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${kol.token}` },
      body: JSON.stringify({ code: g1.codes[0], platform: "android" })
    }),
    env
  );

  await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes/revoke", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-billing-admin-secret": env.BILLING_ADMIN_SECRET },
      body: JSON.stringify({ code: g1.codes[1] })
    }),
    env
  );

  // Query active codes only -> should return 1 code from tb_batch_2 and never expose code_hash
  const activeRes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes?status=active", {
      method: "GET",
      headers: { "x-billing-admin-secret": env.BILLING_ADMIN_SECRET }
    }),
    env
  );
  assert.equal(activeRes.status, 200);
  const activeBody = await activeRes.json();
  assert.equal(activeBody.count, 1);
  assert.equal(activeBody.codes[0].batchName, "tb_batch_2");
  assert.equal(activeBody.codes[0].remainingUses, 1);
  assert.equal("code_hash" in activeBody.codes[0], false);

  // Query batch=xhs_seed_1&status=revoked -> should return 1 revoked code
  const revokedRes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/codes?batch=xhs_seed_1&status=revoked", {
      method: "GET",
      headers: { "x-billing-admin-secret": env.BILLING_ADMIN_SECRET }
    }),
    env
  );
  const revokedBody = await revokedRes.json();
  assert.equal(revokedBody.count, 1);
  assert.equal(revokedBody.codes[0].revoked, true);

  // 3. Direct admin grant (+14 custom days) stacks onto KOL's existing 30-day Pro (~44 days total)
  const grantRes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/grant", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-billing-admin-secret": env.BILLING_ADMIN_SECRET },
      body: JSON.stringify({ username: "KOL_RUSSIAN_01", durationDays: 14, reason: "xhs_kol_collab" })
    }),
    env
  );
  assert.equal(grantRes.status, 200);
  const grantBody = await grantRes.json();
  assert.equal(grantBody.ok, true);
  assert.equal(grantBody.durationDays, 14);
  assert.equal(grantBody.entitlement.isPro, true);
  assert.equal(grantBody.entitlement.source, "admin_grant");
  const daysRemaining = (Date.parse(grantBody.entitlement.expiresAt) - Date.now()) / 86400_000;
  assert.ok(daysRemaining > 43 && daysRemaining < 45, `Expected ~44 stacked days, got ${daysRemaining}`);

  // Verify transaction audit row written
  const txRow = sqlite.prepare("SELECT platform, product_id, environment FROM entitlement_transactions WHERE transaction_id = ?").get(grantBody.transactionId);
  assert.equal(txRow.platform, "admin");
  assert.equal(txRow.product_id, "pro_custom_14d");
  assert.equal(txRow.environment, "admin:xhs_kol_collab");

  // Verify admin/stats counts adminGrant=1
  const stats = await (await handleRequest(
    new Request("https://api.test/v1/billing/admin/stats", {
      method: "GET",
      headers: { "x-billing-admin-secret": env.BILLING_ADMIN_SECRET }
    }),
    env
  )).json();
  assert.equal(stats.users.proBySource.adminGrant, 1);

  // 4. Granting lifetime upgrades permanently, and a subsequent 7d grant never downgrades lifetime
  const lifeRes = await handleRequest(
    new Request("https://api.test/v1/billing/admin/grant", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-billing-admin-secret": env.BILLING_ADMIN_SECRET },
      body: JSON.stringify({ userId: grantBody.user.id, isLifetime: true, reason: "founder_vip" })
    }),
    env
  );
  assert.equal(lifeRes.status, 200);
  assert.equal((await lifeRes.json()).entitlement.isLifetime, true);

  const afterShort = await handleRequest(
    new Request("https://api.test/v1/billing/admin/grant", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-billing-admin-secret": env.BILLING_ADMIN_SECRET },
      body: JSON.stringify({ username: "kol_russian_01", planId: "pro_7d" })
    }),
    env
  );
  assert.equal(afterShort.status, 200);
  assert.equal((await afterShort.json()).entitlement.isLifetime, true);
});





test("Production /v1/billing/ios/sync strictly rejects unsigned, tampered, wrong-env, expired, and cross-account JWS", async () => {
  const fixture = await getStoreKitTestFixture();
  const { env } = makeTestEnv({
    ENVIRONMENT: "production",
    ALLOW_UNSIGNED_IOS_SYNC: "true",
    APPLE_ROOT_CA_SHA256: fixture.rootPin
  });
  const userA = await registerUser(env, "prod_user_a", "ios");
  const userB = await registerUser(env, "prod_user_b", "ios");

  const unsignedRes = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userA.token}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.yearly",
        transactionId: "tx_prod_unsigned",
        bundleId: "com.russianhub.pangyi.ios"
      })
    }),
    env
  );
  assert.equal(unsignedRes.status, 422);
  assert.equal((await unsignedRes.json()).error, "missing_jws_representation");

  const sandboxJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_prod_sandbox",
    originalTransactionId: "tx_prod_sandbox",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Sandbox",
    purchaseDate: Date.now(),
    expiresDate: Date.now() + 86400_000
  });
  const sandboxRes = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userA.token}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.yearly",
        transactionId: "tx_prod_sandbox",
        bundleId: "com.russianhub.pangyi.ios",
        jwsRepresentation: sandboxJws
      })
    }),
    env
  );
  assert.equal(sandboxRes.status, 422);
  assert.equal((await sandboxRes.json()).error, "environment_mismatch");

  const validProdJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_prod_valid_1",
    originalTransactionId: "tx_prod_orig_1",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Production",
    purchaseDate: Date.now(),
    expiresDate: Date.now() + 365 * 86400_000
  });
  const tamperedParts = validProdJws.split(".");
  tamperedParts[2] = tamperedParts[2].slice(0, -2) + (tamperedParts[2].endsWith("AA") ? "BB" : "AA");
  const tamperedRes = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userA.token}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.yearly",
        transactionId: "tx_prod_valid_1",
        bundleId: "com.russianhub.pangyi.ios",
        jwsRepresentation: tamperedParts.join(".")
      })
    }),
    env
  );
  assert.equal(tamperedRes.status, 401);
  assert.equal((await tamperedRes.json()).error, "invalid_jws_signature");

  const expiredJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.monthly",
    transactionId: "tx_prod_expired",
    originalTransactionId: "tx_prod_expired",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Production",
    purchaseDate: Date.now() - 40 * 86400_000,
    expiresDate: Date.now() - 1000
  });
  const expiredRes = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userA.token}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.monthly",
        transactionId: "tx_prod_expired",
        bundleId: "com.russianhub.pangyi.ios",
        jwsRepresentation: expiredJws
      })
    }),
    env
  );
  assert.equal(expiredRes.status, 422);
  assert.equal((await expiredRes.json()).error, "transaction_expired");

  const okRes = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userA.token}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.yearly",
        transactionId: "tx_prod_valid_1",
        bundleId: "com.russianhub.pangyi.ios",
        jwsRepresentation: validProdJws
      })
    }),
    env
  );
  assert.equal(okRes.status, 200);

  const crossJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_prod_valid_2",
    originalTransactionId: "tx_prod_orig_1",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Production",
    purchaseDate: Date.now(),
    expiresDate: Date.now() + 365 * 86400_000
  });
  const crossRes = await handleRequest(
    new Request("https://api.test/v1/billing/ios/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${userB.token}` },
      body: JSON.stringify({
        productId: "com.russianhub.pangyi.ios.pro.yearly",
        transactionId: "tx_prod_valid_2",
        bundleId: "com.russianhub.pangyi.ios",
        jwsRepresentation: crossJws
      })
    }),
    env
  );
  assert.equal(crossRes.status, 409);
  assert.equal((await crossRes.json()).error, "transaction_owned_by_another_account");
});
