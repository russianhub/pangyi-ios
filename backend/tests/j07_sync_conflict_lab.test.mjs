import test from "node:test";
import assert from "node:assert/strict";

import {
  buildFavoriteKey,
  reconcileSyncDomain,
  mergeCheckInEvents,
  mergeTimerEvents,
} from "../src/sync_and_favorites_engine.mjs";

test("J07-02 & J07-10: omitted fields preserve newer server schema while explicit [] and tombstones apply cleanly", () => {
  const serverRecords = [
    {
      bookWordId: "cet4:книга",
      mastery: 3,
      tags: ["noun", "feminine"],
      stressPattern: "кни́га", // newer schema field unknown to legacy client
      updatedAt: "2026-12-30T10:00:00.000Z",
    },
    {
      bookWordId: "cet4:дом",
      mastery: 2,
      tags: ["noun"],
      updatedAt: "2026-12-30T10:00:00.000Z",
    },
  ];

  // Legacy client omits stressPattern (undefined), explicitly clears tags to [], and tombstones cet4:дом
  const clientRecords = [
    {
      bookWordId: "cet4:книга",
      mastery: 4,
      tags: [],
      updatedAt: "2026-12-30T11:00:00.000Z",
    },
    {
      bookWordId: "cet4:дом",
      deleted: true,
      deletedAt: "2026-12-30T11:05:00.000Z",
    },
  ];

  const res = reconcileSyncDomain({
    domain: "wordbooks",
    baseRevision: 5,
    serverRevision: 5,
    serverRecords,
    clientRecords,
  });

  assert.equal(res.status, 200);
  assert.equal(res.revision, 6);
  const kniga = res.records.find((r) => r.bookWordId === "cet4:книга");
  assert.equal(kniga.mastery, 4);
  assert.deepEqual(kniga.tags, [], "Explicit empty array must replace previous tags");
  assert.equal(kniga.stressPattern, "кни́га", "Omitted field from older client must NOT wipe server field");

  const dom = res.records.find((r) => r.bookWordId === "cet4:дом");
  assert.equal(dom.deleted, true);

  // A06-14: Reconnecting stale device with older update must NOT resurrect tombstoned record
  const staleRes = reconcileSyncDomain({
    domain: "wordbooks",
    baseRevision: 6,
    serverRevision: 6,
    serverRecords: res.records,
    clientRecords: [
      { bookWordId: "cet4:дом", mastery: 5, updatedAt: "2026-12-30T10:30:00.000Z" },
    ],
  });
  const domAfterStale = staleRes.records.find((r) => r.bookWordId === "cet4:дом");
  assert.equal(domAfterStale.deleted, true, "Tombstone must remain effective against older reconnecting device");
});

test("J07-03, J07-06, J07-07 & A06-12: concurrent mastery, reading note, and delete-vs-grade conflicts surface diff and respect choice", () => {
  const serverRecords = [
    {
      senseId: "sense:за́мок#castle",
      mastery: 3,
      noteText: "iOS 笔记：中世纪城堡",
      updatedAt: "2026-12-30T10:00:00.000Z",
    },
    {
      senseId: "sense:старый#old",
      deleted: true,
      deletedAt: "2026-12-30T10:05:00.000Z",
    },
  ];

  const clientRecords = [
    {
      senseId: "sense:за́мок#castle",
      mastery: 5,
      noteText: "Android 笔记：注意重音在第一音节",
      updatedAt: "2026-12-30T10:01:00.000Z",
    },
    {
      senseId: "sense:старый#old",
      grade: 4,
      updatedAt: "2026-12-30T10:02:00.000Z",
    },
  ];

  const res = reconcileSyncDomain({
    domain: "review_cards",
    baseRevision: 2,
    serverRevision: 2,
    serverRecords,
    clientRecords,
    detectFieldConflicts: true,
    resolutions: {
      "sense:за́мок#castle": "merge_higher_mastery",
    },
  });

  assert.equal(res.status, 200);
  const types = res.conflicts.map((c) => c.type);
  assert.ok(types.includes("mastery_conflict"));
  assert.ok(types.includes("deleted_vs_graded"));

  const mergedCastle = res.records.find((r) => r.senseId === "sense:за́мок#castle");
  assert.equal(mergedCastle.mastery, 5);

  // Deleted-vs-graded must stay deleted until user explicitly picks keep_client
  const deletedCard = res.records.find((r) => r.senseId === "sense:старый#old");
  assert.equal(deletedCard.deleted, true);

  // Reading note keep_server choice
  const noteConflict = reconcileSyncDomain({
    domain: "review_cards",
    baseRevision: 2,
    serverRevision: 2,
    serverRecords: [{ senseId: "article:1#p2", noteText: "Server v1", updatedAt: "2026-12-30T10:00:00.000Z" }],
    clientRecords: [{ senseId: "article:1#p2", noteText: "Client v2", updatedAt: "2026-12-30T10:02:00.000Z" }],
    detectFieldConflicts: true,
    resolutions: { "article:1#p2": "keep_server" },
  });
  assert.equal(noteConflict.conflicts[0].type, "note_conflict");
  assert.deepEqual(noteConflict.conflicts[0].diff, { server: "Server v1", client: "Client v2" });
  assert.equal(noteConflict.records[0].noteText, "Server v1");
});

test("J07-04 & J07-05 & A06-07: timezone-safe local-day check-in dedup and eventId timer dedup", () => {
  // 2026-12-30T16:30:00Z in UTC+8 (Beijing) is 2026-12-31 00:30 -> localDate 2026-12-31
  // 2026-12-31T10:00:00Z in UTC+8 (Beijing) is 2026-12-31 18:00 -> same localDate 2026-12-31
  const checkIns = mergeCheckInEvents([
    { eventId: "ci-1", timestampIso: "2026-12-30T16:30:00.000Z", tzOffsetMinutes: 480 },
    { eventId: "ci-2", timestampIso: "2026-12-31T10:00:00.000Z", tzOffsetMinutes: 480 },
    { eventId: "ci-3", timestampIso: "2026-12-30T10:00:00.000Z", tzOffsetMinutes: 480 },
  ]);
  assert.equal(checkIns.checkInCount, 2);
  assert.deepEqual(checkIns.uniqueDays, ["2026-12-30", "2026-12-31"]);
  assert.equal(checkIns.duplicates.length, 1);

  // Timer events deduplicated strictly by eventId (never naive addition on retry)
  const timers = mergeTimerEvents(
    [{ eventId: "tm-001", durationSeconds: 300 }],
    [
      { eventId: "tm-001", durationSeconds: 300 }, // retried duplicate
      { eventId: "tm-002", durationSeconds: 180 },
    ]
  );
  assert.equal(timers.totalSeconds, 480);
  assert.deepEqual(timers.duplicateEventIds, ["tm-001"]);
});

test("J07-08, J07-09, J07-11, J07-12, J07-13 & A06-13: multi-sense favorite merge, idempotent replay, account isolation, and payload cap", () => {
  // J07-08: Same word with different stress/senses must NOT collide
  const favCastle = {
    favoriteKey: buildFavoriteKey({ word: "за́мок", sense: "城堡", sourceId: "dict" }),
    word: "за́мок",
    sense: "城堡",
    updatedAt: "2026-12-30T10:00:00.000Z",
  };
  const favLock = {
    favoriteKey: buildFavoriteKey({ word: "замо́к", sense: "锁", sourceId: "dict" }),
    word: "замо́к",
    sense: "锁",
    updatedAt: "2026-12-30T10:01:00.000Z",
  };
  assert.notEqual(favCastle.favoriteKey, favLock.favoriteKey);

  // J07-13: Commutative out-of-order replay produces identical business state
  const orderAB = reconcileSyncDomain({
    domain: "favorites",
    baseRevision: 0,
    serverRevision: 0,
    serverRecords: [favCastle],
    clientRecords: [favLock],
  });
  const orderBA = reconcileSyncDomain({
    domain: "favorites",
    baseRevision: 0,
    serverRevision: 0,
    serverRecords: [favLock],
    clientRecords: [favCastle],
  });
  assert.equal(orderAB.records.length, 2);
  assert.equal(orderBA.records.length, 2);
  assert.deepEqual(
    orderAB.records.map((r) => r.favoriteKey).sort(),
    orderBA.records.map((r) => r.favoriteKey).sort()
  );

  // J07-09 / A06-13: Interrupted response retry with same idempotencyKey does NOT bump revision
  const replay = reconcileSyncDomain({
    domain: "favorites",
    baseRevision: 1,
    serverRevision: 1,
    idempotencyKey: "idem-abc-123",
    appliedKeys: ["idem-abc-123"],
    serverRecords: orderAB.records,
    clientRecords: [favLock],
  });
  assert.equal(replay.status, 200);
  assert.equal(replay.idempotent, true);
  assert.equal(replay.revision, 1);

  // J07-11: Account switch isolates queued pushes from old account
  const crossAccount = reconcileSyncDomain({
    domain: "favorites",
    baseRevision: 1,
    serverRevision: 1,
    sessionAccountId: "acct-new",
    payloadAccountId: "acct-old",
    serverRecords: [],
    clientRecords: [favCastle],
  });
  assert.equal(crossAccount.status, 403);
  assert.equal(crossAccount.error, "account_mismatch");
  assert.equal(crossAccount.records.length, 0);

  // J07-12: Oversized payload returns 413 with preserveLocalQueue: true
  const oversized = reconcileSyncDomain({
    domain: "favorites",
    baseRevision: 1,
    serverRevision: 1,
    maxPayloadBytes: 32,
    serverRecords: [],
    clientRecords: [favCastle, favLock],
  });
  assert.equal(oversized.status, 413);
  assert.equal(oversized.error, "payload_too_large");
  assert.equal(oversized.preserveLocalQueue, true);
});
