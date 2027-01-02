/**
 * A06 / B05 / E03 / J07 — 8-Domain Sync Protocol Engine, Sync Conflict Lab,
 * Favorites Integrity Guard & Custom Wordlist Importer.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

export const SYNC_DOMAINS_V2 = Object.freeze([
  Object.freeze({ name: "favorites", version: 2, primaryKey: "favoriteKey", ownership: "merge_lww" }),
  Object.freeze({ name: "wordbooks", version: 2, primaryKey: "bookWordId", ownership: "merge_lww" }),
  Object.freeze({ name: "review_cards", version: 2, primaryKey: "senseId", ownership: "merge_lww" }),
  Object.freeze({ name: "mistakes", version: 2, primaryKey: "mistakeId", ownership: "merge_union" }),
  Object.freeze({ name: "study_logs", version: 2, primaryKey: "dateIso", ownership: "merge_max" }),
  Object.freeze({ name: "study_plan", version: 2, primaryKey: "planId", ownership: "server_lww" }),
  Object.freeze({ name: "course_progress", version: 2, primaryKey: "lessonId", ownership: "merge_union" }),
  Object.freeze({ name: "preferences", version: 2, primaryKey: "prefKey", ownership: "server_lww" }),
]);

/**
 * B05-01 / B05-02 / E03-07 / J07-08: Build collision-safe favorite key preserving stress (U+0301),
 * ё, sense, and source context.
 * Prevents `за́мок` (城堡) and `замо́к` (锁) or `все` and `всё` from collapsing into the same ID.
 */
export function buildFavoriteKey({ word = "", sense = "", sourceId = "" } = {}) {
  const normWord = String(word || "").trim().normalize("NFC");
  const normSense = String(sense || "").trim().toLowerCase();
  const normSrc = String(sourceId || "").trim();
  return `${normWord}||${normSense}||${normSrc}`;
}

/**
 * B05-03 / B05-04: Safe loader for favorites JSON. Never overwrites a corrupt file with [].
 */
export function parseFavoritesPayloadSafe(rawJson) {
  if (typeof rawJson !== "string" || !rawJson.trim()) {
    return { ok: false, error: "empty_or_non_string", preserveExistingFile: true, items: null };
  }
  let parsed;
  try {
    parsed = JSON.parse(rawJson);
  } catch {
    return { ok: false, error: "corrupt_json", preserveExistingFile: true, items: null };
  }
  if (!Array.isArray(parsed)) {
    return { ok: false, error: "expected_array", preserveExistingFile: true, items: null };
  }
  const seen = new Map();
  const duplicates = [];
  for (const item of parsed) {
    if (!item || typeof item !== "object" || !String(item.word || "").trim()) continue;
    const key = buildFavoriteKey(item);
    if (seen.has(key)) {
      duplicates.push(key);
    } else {
      seen.set(key, { ...item, favoriteKey: key });
    }
  }
  return {
    ok: true,
    preserveExistingFile: false,
    totalRaw: parsed.length,
    uniqueCount: seen.size,
    duplicates,
    items: Array.from(seen.values()),
  };
}

/**
 * J07-02 / J07-10: Merge defined fields from incoming record onto base record without wiping
 * newer schema fields that an older client omitted (`undefined`). Explicit `[]` or `null` ARE preserved.
 */
function mergeDefinedFields(baseRecord, incomingRecord) {
  const merged = { ...baseRecord };
  for (const [key, val] of Object.entries(incomingRecord || {})) {
    if (val !== undefined) {
      merged[key] = val;
    }
  }
  return merged;
}

/**
 * J07-04: Normalize a check-in timestamp to its local calendar day (`YYYY-MM-DD`) using
 * `tzOffsetMinutes` (e.g. +480 for UTC+8 Beijing, +180 for UTC+3 Moscow) and deduplicate
 * check-ins per local day so timezone changes or retries never double-count a day.
 */
export function mergeCheckInEvents(events = []) {
  const byLocalDay = new Map();
  const duplicates = [];
  for (const ev of events || []) {
    if (!ev || !ev.timestampIso) continue;
    const utcMs = Date.parse(String(ev.timestampIso));
    if (!Number.isFinite(utcMs)) continue;
    const offsetMin = Number.isFinite(Number(ev.tzOffsetMinutes)) ? Number(ev.tzOffsetMinutes) : 0;
    const localDate = new Date(utcMs + offsetMin * 60_000).toISOString().slice(0, 10);
    if (byLocalDay.has(localDate)) {
      duplicates.push({ localDate, eventId: ev.eventId || null });
    } else {
      byLocalDay.set(localDate, { ...ev, localDate });
    }
  }
  return {
    uniqueDays: Array.from(byLocalDay.keys()).sort(),
    checkInCount: byLocalDay.size,
    records: Array.from(byLocalDay.values()),
    duplicates,
  };
}

/**
 * J07-05 / A06-07: Deduplicate study timer events strictly by `eventId` instead of naive addition.
 */
export function mergeTimerEvents(existingEvents = [], incomingEvents = []) {
  const byId = new Map();
  const duplicateEventIds = [];
  for (const ev of existingEvents || []) {
    if (!ev || !ev.eventId) continue;
    const id = String(ev.eventId);
    byId.set(id, { ...ev, durationSeconds: Math.max(0, Number(ev.durationSeconds || 0)) });
  }
  for (const ev of incomingEvents || []) {
    if (!ev || !ev.eventId) continue;
    const id = String(ev.eventId);
    if (byId.has(id)) {
      duplicateEventIds.push(id);
    } else {
      byId.set(id, { ...ev, durationSeconds: Math.max(0, Number(ev.durationSeconds || 0)) });
    }
  }
  const events = Array.from(byId.values());
  const totalSeconds = events.reduce((sum, e) => sum + e.durationSeconds, 0);
  return { events, totalSeconds, duplicateEventIds };
}

/**
 * A06 / J07: Optimistic concurrency, idempotent merge, tombstone preservation,
 * account isolation, payload cap guard, and structured conflict reporting for 8-domain sync.
 */
export function reconcileSyncDomain({
  domain,
  baseRevision = 0,
  serverRevision = 0,
  idempotencyKey = "",
  appliedKeys = [],
  serverRecords = [],
  clientRecords = [],
  sessionAccountId = null,
  payloadAccountId = null,
  maxPayloadBytes = 0,
  detectFieldConflicts = false,
  resolutions = {},
} = {}) {
  const spec = SYNC_DOMAINS_V2.find((d) => d.name === domain);
  if (!spec) return { status: 400, error: "unknown_sync_domain" };

  // J07-11: Cross-account queue isolation
  if (sessionAccountId && payloadAccountId && String(sessionAccountId) !== String(payloadAccountId)) {
    return {
      status: 403,
      error: "account_mismatch",
      rejectedCount: (clientRecords || []).length,
      records: serverRecords,
    };
  }

  // J07-12: Payload size guard — reject oversized batch while signaling client to preserve local queue
  if (Number(maxPayloadBytes) > 0) {
    const byteLen = new TextEncoder().encode(JSON.stringify(clientRecords || [])).length;
    if (byteLen > Number(maxPayloadBytes)) {
      return {
        status: 413,
        error: "payload_too_large",
        payloadBytes: byteLen,
        maxPayloadBytes: Number(maxPayloadBytes),
        preserveLocalQueue: true,
        records: serverRecords,
      };
    }
  }

  // A06-13 / J07-09: Idempotent replay without incrementing revision
  if (idempotencyKey && (appliedKeys || []).includes(idempotencyKey)) {
    return { status: 200, idempotent: true, revision: serverRevision, records: serverRecords, conflicts: [] };
  }

  if (Number(baseRevision) !== Number(serverRevision)) {
    return {
      status: 409,
      error: "sync_conflict",
      serverRevision,
      expectedBaseRevision: serverRevision,
    };
  }

  const pk = spec.primaryKey;
  const merged = new Map();
  const conflicts = [];

  for (const r of serverRecords || []) {
    if (r && r[pk] !== undefined) merged.set(String(r[pk]), { ...r });
  }

  for (const r of clientRecords || []) {
    if (!r || r[pk] === undefined) continue;
    const k = String(r[pk]);
    const prev = merged.get(k);
    if (!prev) {
      merged.set(k, { ...r });
      continue;
    }

    const choice = resolutions?.[k] || null;
    const prevTs = Date.parse(String(prev.deletedAt || prev.updatedAt || "")) || 0;
    const nextTs = Date.parse(String(r.deletedAt || r.updatedAt || "")) || 0;

    // J07-07 / A06-14: Tombstone vs active edit/grade conflict
    if (prev.deleted === true && r.deleted !== true) {
      if (r.grade !== undefined || r.reviewRating !== undefined) {
        conflicts.push({
          primaryKey: k,
          type: "deleted_vs_graded",
          serverRecord: prev,
          clientRecord: r,
          prompt: "该词已在另一设备删除，是否恢复并保留本次评分？",
        });
        if (choice === "keep_client") {
          merged.set(k, { ...mergeDefinedFields(prev, r), deleted: false, deletedAt: null });
        }
        continue;
      }
      // Old device reconnecting after delete: tombstone stays effective unless newer explicit restore
      if (prevTs >= nextTs) {
        continue;
      }
    }

    // Client explicitly deleting with tombstone
    if (r.deleted === true && prev.deleted !== true) {
      if (nextTs >= prevTs) {
        merged.set(k, { ...mergeDefinedFields(prev, r), deleted: true, deletedAt: r.deletedAt || r.updatedAt || new Date().toISOString() });
      }
      continue;
    }

    // J07-03 & J07-06: Concurrent mastery or reading note conflict detection with explicit choice
    if (detectFieldConflicts) {
      if (prev.mastery !== undefined && r.mastery !== undefined && prev.mastery !== r.mastery) {
        conflicts.push({
          primaryKey: k,
          type: "mastery_conflict",
          serverValue: prev.mastery,
          clientValue: r.mastery,
        });
        if (choice === "keep_server") continue;
        if (choice === "keep_client") {
          merged.set(k, mergeDefinedFields(prev, r));
          continue;
        }
        if (choice === "merge_higher_mastery") {
          merged.set(k, mergeDefinedFields(prev, { ...r, mastery: Math.max(Number(prev.mastery), Number(r.mastery)) }));
          continue;
        }
      }
      if (prev.noteText !== undefined && r.noteText !== undefined && prev.noteText !== r.noteText) {
        conflicts.push({
          primaryKey: k,
          type: "note_conflict",
          serverValue: prev.noteText,
          clientValue: r.noteText,
          diff: { server: prev.noteText, client: r.noteText },
        });
        if (choice === "keep_server") continue;
        if (choice === "keep_client") {
          merged.set(k, mergeDefinedFields(prev, r));
          continue;
        }
      }
    }

    // Default LWW with J07-02/J07-10 omitted-field preservation
    if (nextTs >= prevTs) {
      merged.set(k, mergeDefinedFields(prev, r));
    } else {
      // Preserve any newly introduced fields from server if client is older
      merged.set(k, mergeDefinedFields(r, prev));
    }
  }

  return {
    status: 200,
    idempotent: false,
    revision: Number(serverRevision) + 1,
    records: Array.from(merged.values()),
    conflicts,
  };
}

/**
 * E03-06 / E03-08 / E03-09: Parse UTF-8 CSV/TSV custom wordlist with Russian & Chinese headers and dedupe.
 */
export function importCustomWordlistUtf8(rawText) {
  const cleaned = String(rawText || "").replace(/^\uFEFF/, "").trim();
  if (!cleaned) return { ok: false, error: "empty_input", entries: [], duplicates: [] };
  const lines = cleaned.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
  if (lines.length < 2) return { ok: false, error: "missing_rows", entries: [], duplicates: [] };

  const sep = lines[0].includes("\t") ? "\t" : ",";
  const headers = lines[0].split(sep).map((h) => h.trim().toLowerCase());
  const ruIdx = headers.findIndex((h) => ["ru", "russian", "俄文", "俄语"].includes(h));
  const zhIdx = headers.findIndex((h) => ["zh", "chinese", "中文", "释义"].includes(h));
  const exIdx = headers.findIndex((h) => ["example", "例句"].includes(h));
  if (ruIdx < 0 || zhIdx < 0) return { ok: false, error: "missing_required_columns", entries: [], duplicates: [] };

  const seen = new Set();
  const entries = [];
  const duplicates = [];
  for (let i = 1; i < lines.length; i++) {
    const cols = lines[i].split(sep).map((c) => c.trim());
    const ru = cols[ruIdx] || "";
    const zh = cols[zhIdx] || "";
    const example = exIdx >= 0 ? (cols[exIdx] || "") : "";
    if (!ru || !zh) continue;
    const key = buildFavoriteKey({ word: ru, sense: zh });
    if (seen.has(key)) {
      duplicates.push({ line: i + 1, ru, zh });
      continue;
    }
    seen.add(key);
    entries.push({ key, ru, zh, example });
  }
  return { ok: true, entries, duplicates };
}
