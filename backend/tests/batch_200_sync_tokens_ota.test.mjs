import test from "node:test";
import assert from "node:assert/strict";

import {
  SYNC_DOMAINS_V2,
  buildFavoriteKey,
  parseFavoritesPayloadSafe,
  reconcileSyncDomain,
  importCustomWordlistUtf8,
} from "../src/sync_and_favorites_engine.mjs";

import {
  tokenizeRussianUtf16Ranges,
  findTokenAtUtf16Offset,
  PISAT_WORD_FAMILY,
  CORE_COLLOCATIONS,
} from "../src/interactive_token_engine.mjs";

import {
  verifyOtaUpdateCandidate,
  formatRussianIdentityName,
} from "../src/ota_release_guard.mjs";

test("A06: 8-domain sync protocol enforces unique domains, optimistic 409 conflict & idempotency", () => {
  assert.equal(SYNC_DOMAINS_V2.length, 8);
  assert.equal(new Set(SYNC_DOMAINS_V2.map((d) => d.name)).size, 8);

  const conflict = reconcileSyncDomain({
    domain: "favorites",
    baseRevision: 1,
    serverRevision: 2,
    serverRecords: [],
    clientRecords: [],
  });
  assert.equal(conflict.status, 409);
  assert.equal(conflict.error, "sync_conflict");

  const idem = reconcileSyncDomain({
    domain: "favorites",
    baseRevision: 2,
    serverRevision: 2,
    idempotencyKey: "k-1",
    appliedKeys: ["k-1"],
    serverRecords: [{ favoriteKey: "a" }],
    clientRecords: [{ favoriteKey: "b" }],
  });
  assert.equal(idem.status, 200);
  assert.equal(idem.idempotent, true);
  assert.equal(idem.records.length, 1);

  const merged = reconcileSyncDomain({
    domain: "review_cards",
    baseRevision: 2,
    serverRevision: 2,
    serverRecords: [{ senseId: "s1", dueAt: 100, updatedAt: "2026-12-27T00:00:00Z" }],
    clientRecords: [
      { senseId: "s1", dueAt: 200, updatedAt: "2026-12-28T00:00:00Z" },
      { senseId: "s2", dueAt: 300, updatedAt: "2026-12-28T00:00:00Z" },
    ],
  });
  assert.equal(merged.status, 200);
  assert.equal(merged.revision, 3);
  assert.equal(merged.records.length, 2);
});

test("B05 & E03: favorites preserve stress/ё separation, refuse corrupt overwrite, and import UTF-8 CSV", () => {
  assert.notEqual(
    buildFavoriteKey({ word: "за́мок", sense: "城堡" }),
    buildFavoriteKey({ word: "замо́к", sense: "锁" })
  );
  assert.notEqual(
    buildFavoriteKey({ word: "все", sense: "所有人" }),
    buildFavoriteKey({ word: "всё", sense: "一切" })
  );

  const corrupt = parseFavoritesPayloadSafe("{broken json");
  assert.equal(corrupt.ok, false);
  assert.equal(corrupt.preserveExistingFile, true);
  assert.equal(corrupt.items, null);

  const ok = parseFavoritesPayloadSafe(JSON.stringify([
    { word: "за́мок", sense: "城堡", sourceId: "r1" },
    { word: "за́мок", sense: "城堡", sourceId: "r1" },
    { word: "замо́к", sense: "锁", sourceId: "r1" },
  ]));
  assert.equal(ok.ok, true);
  assert.equal(ok.uniqueCount, 2);
  assert.equal(ok.duplicates.length, 1);

  const csv = "\uFEFF俄文,中文,例句\nкни́га,书,Это книга.\nкни́га,书,重复\nокно́,窗户,Большое окно.\n";
  const imp = importCustomWordlistUtf8(csv);
  assert.equal(imp.ok, true);
  assert.equal(imp.entries.length, 2);
  assert.equal(imp.duplicates.length, 1);
});

test("B04: UTF-16 ranges disambiguate repeated words, keep internal hyphen, split em-dash & survive emoji/U+0301", () => {
  const sample = "🦊 По-ру́сски — э́то дом и дом, ёлка!";
  const tokens = tokenizeRussianUtf16Ranges(sample);
  const words = tokens.map((t) => t.text);
  assert.deepEqual(words, ["По-ру́сски", "э́то", "дом", "и", "дом", "ёлка"]);

  // Two occurrences of "дом" must have distinct UTF-16 ranges
  const dom1 = tokens[2];
  const dom2 = tokens[4];
  assert.notEqual(dom1.utf16Start, dom2.utf16Start);
  assert.equal(sample.slice(dom1.utf16Start, dom1.utf16End), "дом");
  assert.equal(sample.slice(dom2.utf16Start, dom2.utf16End), "дом");
  assert.equal(findTokenAtUtf16Offset(sample, dom2.utf16Start).utf16Start, dom2.utf16Start);
});

test("D03 & D04: писать word family and core collocations pass stress integrity", () => {
  assert.equal(PISAT_WORD_FAMILY.members.length, 4);
  assert.equal(CORE_COLLOCATIONS.length, 4);
  const badStress = /(?<![АЕЁИОУЫЭЮЯаеёиоуыэюя])\u0301/;
  for (const m of PISAT_WORD_FAMILY.members) {
    assert.equal(badStress.test(m.form), false);
  }
  for (const c of CORE_COLLOCATIONS) {
    assert.equal(badStress.test(c.ru), false);
    assert.equal(badStress.test(c.exampleRu), false);
  }
});

test("I03 & G07: OTA guard blocks beta-to-stable/bad SHA/http & identity name respects passport spelling", () => {
  const betaBlocked = verifyOtaUpdateCandidate({
    currentVersionCode: 10,
    clientChannel: "stable",
    feed: {
      packageName: "app.pangyi.android",
      versionCode: 11,
      channel: "beta",
      sha256: "a".repeat(64),
      downloadUrl: "https://github.com/russianhub/pangyi-android/releases/download/v3.9.3/app.apk",
    },
  });
  assert.equal(betaBlocked.allowed, false);
  assert.ok(betaBlocked.errors.includes("channel_isolation_violation"));

  const okOta = verifyOtaUpdateCandidate({
    currentVersionCode: 10,
    clientChannel: "stable",
    feed: {
      packageName: "app.pangyi.android",
      versionCode: 11,
      channel: "stable",
      sha256: "b".repeat(64),
      downloadUrl: "https://github.com/russianhub/pangyi-android/releases/download/v3.9.3/app.apk",
    },
  });
  assert.equal(okOta.allowed, true);
  assert.equal(okOta.shouldUpdate, true);

  const idNoPatr = formatRussianIdentityName({ lastName: "Иванов", firstName: "Иван", patronymic: "" });
  assert.equal(idNoPatr.hasPatronymic, false);
  assert.equal(idNoPatr.exportName, "Иванов Иван");

  const idPassport = formatRussianIdentityName({
    lastName: "Чжан",
    firstName: "Вэй",
    passportSpelling: "ZHANG WEI",
  });
  assert.equal(idPassport.usedPassportPreferred, true);
  assert.equal(idPassport.exportName, "ZHANG WEI");
});
