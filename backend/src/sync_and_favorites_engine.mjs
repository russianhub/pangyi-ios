/**
 * A06 / B05 / E03 — 8-Domain Sync Protocol Engine, Favorites Integrity Guard & Custom Wordlist Importer.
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
 * B05-01 / B05-02 / E03-07: Build collision-safe favorite key preserving stress (U+0301), ё, sense, and source context.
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
 * A06: Optimistic concurrency & idempotent merge for 8-domain cross-platform sync.
 */
export function reconcileSyncDomain({
  domain,
  baseRevision = 0,
  serverRevision = 0,
  idempotencyKey = "",
  appliedKeys = [],
  serverRecords = [],
  clientRecords = [],
} = {}) {
  const spec = SYNC_DOMAINS_V2.find((d) => d.name === domain);
  if (!spec) return { status: 400, error: "unknown_sync_domain" };
  if (idempotencyKey && (appliedKeys || []).includes(idempotencyKey)) {
    return { status: 200, idempotent: true, revision: serverRevision, records: serverRecords };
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
  for (const r of serverRecords || []) {
    if (r && r[pk] !== undefined) merged.set(String(r[pk]), { ...r });
  }
  for (const r of clientRecords || []) {
    if (!r || r[pk] === undefined) continue;
    const k = String(r[pk]);
    const prev = merged.get(k);
    if (!prev) {
      merged.set(k, { ...r });
    } else {
      const prevTs = Date.parse(String(prev.updatedAt || "")) || 0;
      const nextTs = Date.parse(String(r.updatedAt || "")) || 0;
      if (nextTs >= prevTs) merged.set(k, { ...prev, ...r });
    }
  }
  return {
    status: 200,
    idempotent: false,
    revision: Number(serverRevision) + 1,
    records: Array.from(merged.values()),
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
