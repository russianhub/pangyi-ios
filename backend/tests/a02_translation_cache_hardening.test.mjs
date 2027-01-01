import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";

if (!globalThis.crypto) globalThis.crypto = webcrypto;

import {
  handleRequest,
  buildVersionedTranslationCacheKey,
  APPROVED_PUBLIC_PHRASE_IDS,
} from "../src/worker.mjs";

function makeTranslateReq(body) {
  return new Request("https://api.example.com/v1/translate", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

test("A02-03: disabling cache purges surviving in-memory cache and blocks legacy unversioned key readback", async () => {
  const memCache = new Map();
  let upstreamCalls = 0;
  const legacyUnversionedRow = new Map();

  const db = {
    prepare(sql) {
      let params = [];
      return {
        bind(...p) { params = p; return this; },
        async first() {
          if (sql.includes("FROM translation_cache")) {
            return legacyUnversionedRow.get(params[0]) || null;
          }
          return null;
        },
        async run() { return { meta: { changes: 1 } }; },
        async all() { return { results: [] }; },
      };
    },
  };

  // Seed a legacy unversioned key (pre-v2) in D1
  const legacyHash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode("zh-Hans|ru|你好"));
  const legacyKey = [...new Uint8Array(legacyHash)].map((b) => b.toString(16).padStart(2, "0")).join("");
  legacyUnversionedRow.set(legacyKey, { translation: "STALE_LEGACY_ENTRY", updated_at: new Date().toISOString() });

  const envEnabled = {
    ENVIRONMENT: "dev",
    DB: db,
    _memoryTranslationCache: memCache,
    TRANSLATE_ENABLED: "true",
    TRANSLATE_CACHE_ENABLED: "true",
    REQUIRE_CLIENT_SIGNATURE: "false",
    DAILY_TRANSLATE_LIMIT: "100",
    translateProvider: async () => {
      upstreamCalls += 1;
      return `Привет-${upstreamCalls}`;
    },
  };

  // First call MUST miss legacy unversioned D1 row and call upstream
  const r1 = await handleRequest(makeTranslateReq({ text: "你好", source: "zh-Hans", target: "ru" }), envEnabled);
  assert.equal(r1.status, 200);
  const b1 = await r1.json();
  assert.equal(b1.translation, "Привет-1");
  assert.equal(b1.cached, false);
  assert.equal(memCache.size, 1);

  // Now disable cache: surviving in-memory cache MUST be purged immediately and upstream called again
  const envDisabled = { ...envEnabled, TRANSLATE_CACHE_ENABLED: "false" };
  const r2 = await handleRequest(makeTranslateReq({ text: "你好", source: "zh-Hans", target: "ru" }), envDisabled);
  assert.equal(r2.status, 200);
  const b2 = await r2.json();
  assert.equal(b2.translation, "Привет-2");
  assert.equal(memCache.size, 0, "Surviving in-memory cache must be purged when cache is disabled");
});

test("A02-04: public-only mode restricts shared cache strictly to approved publicPhraseId entries", async () => {
  const memCache = new Map();
  let upstreamCalls = 0;
  const env = {
    ENVIRONMENT: "dev",
    _memoryTranslationCache: memCache,
    TRANSLATE_ENABLED: "true",
    TRANSLATE_CACHE_ENABLED: "true",
    TRANSLATE_CACHE_PUBLIC_ONLY: "true",
    REQUIRE_CLIENT_SIGNATURE: "false",
    DAILY_TRANSLATE_LIMIT: "100",
    translateProvider: async (text) => {
      upstreamCalls += 1;
      return `TR:${text}:${upstreamCalls}`;
    },
  };

  assert.ok(APPROVED_PUBLIC_PHRASE_IDS.has("greet_hello"));

  // Unapproved or missing publicPhraseId MUST bypass cache
  const unapproved = await handleRequest(
    makeTranslateReq({ text: "你好", source: "zh-Hans", target: "ru", publicPhraseId: "unapproved_custom_id" }),
    env
  );
  assert.equal(unapproved.status, 200);
  assert.equal(unapproved.headers.get("X-Pangyi-Translate-Cache"), "BYPASS-PRIVATE");
  assert.equal(memCache.size, 0);

  // Approved publicPhraseId caches and hits on second call
  const approved1 = await handleRequest(
    makeTranslateReq({ text: "你好", source: "zh-Hans", target: "ru", publicPhraseId: "greet_hello" }),
    env
  );
  assert.equal(approved1.headers.get("X-Pangyi-Translate-Cache"), "MISS");
  const approved2 = await handleRequest(
    makeTranslateReq({ text: "你好", source: "zh-Hans", target: "ru", publicPhraseId: "greet_hello" }),
    env
  );
  assert.equal(approved2.headers.get("X-Pangyi-Translate-Cache"), "HIT");
  assert.equal(upstreamCalls, 2);
});

test("A02-05 & A02-06: cache partitions by direction + contentVersion and enforces fixed TTL without sliding extension", async () => {
  const keyZhRuV1 = await buildVersionedTranslationCacheKey({
    source: "zh-Hans", target: "ru", text: "你好", publicPhraseId: "greet_hello", contentVersion: "2026.1",
  });
  const keyRuZhV1 = await buildVersionedTranslationCacheKey({
    source: "ru", target: "zh-Hans", text: "你好", publicPhraseId: "greet_hello", contentVersion: "2026.1",
  });
  const keyZhRuV2 = await buildVersionedTranslationCacheKey({
    source: "zh-Hans", target: "ru", text: "你好", publicPhraseId: "greet_hello", contentVersion: "2026.2",
  });
  assert.notEqual(keyZhRuV1, keyRuZhV1, "Direction must partition cache key");
  assert.notEqual(keyZhRuV1, keyZhRuV2, "Content version must partition cache key");

  // Fixed TTL test: hit before expiry must NOT extend expiration
  const memCache = new Map();
  let upstreamCalls = 0;
  const env = {
    ENVIRONMENT: "dev",
    _memoryTranslationCache: memCache,
    TRANSLATE_ENABLED: "true",
    TRANSLATE_CACHE_ENABLED: "true",
    TRANSLATE_CACHE_PUBLIC_ONLY: "true",
    TRANSLATE_CACHE_TTL_SECONDS: "1",
    REQUIRE_CLIENT_SIGNATURE: "false",
    DAILY_TRANSLATE_LIMIT: "100",
    translateProvider: async () => {
      upstreamCalls += 1;
      return `Привет-ttl-${upstreamCalls}`;
    },
  };

  const first = await handleRequest(
    makeTranslateReq({ text: "你好", source: "zh-Hans", target: "ru", publicPhraseId: "greet_hello" }),
    env
  );
  assert.equal((await first.json()).cached, false);

  // Hit at ~200ms -> should hit, and must NOT push expiresAtMs forward
  await new Promise((r) => setTimeout(r, 200));
  const entryBeforeHit = [...memCache.values()][0];
  const hit = await handleRequest(
    makeTranslateReq({ text: "你好", source: "zh-Hans", target: "ru", publicPhraseId: "greet_hello" }),
    env
  );
  assert.equal((await hit.json()).cached, true);
  const entryAfterHit = [...memCache.values()][0];
  assert.equal(entryAfterHit.expiresAtMs, entryBeforeHit.expiresAtMs, "Cache hit must NEVER extend fixed TTL");
});
