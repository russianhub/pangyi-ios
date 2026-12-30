import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const REVIEW_QUEUE_PATH = path.resolve(
  fileURLToPath(new URL("../../docs/lexicon_review_queue.tsv", import.meta.url))
);

export function loadPendingReviewIds(queuePath = REVIEW_QUEUE_PATH) {
  const ids = new Set();
  if (!fs.existsSync(queuePath)) return ids;
  const lines = fs.readFileSync(queuePath, "utf8").trim().split(/\r?\n/);
  for (let i = 1; i < lines.length; i += 1) {
    const cols = lines[i].split("\t");
    if (cols.length >= 5 && cols[4].trim() === "pending_linguist_review") {
      ids.add(cols[0].trim());
    }
  }
  return ids;
}

/**
 * Verified lexeme import, deduplication, and rollback drill.
 * NOTE: The seed corpus is a curated verified subset (not a full dictionary).
 * Zero external network calls; safe for local verification and CI drills.
 */

export const CORPUS_SCOPE_NOTICE =
  "verified_subset_only: Seed corpus contains manually verified entries only and must not be labeled as a full dictionary.";

export function normalizeLexemeKey(lemma, glossZh) {
  const cleanLemma = String(lemma || "")
    .normalize("NFC")
    .replace(/\u0301/g, "")
    .trim()
    .toLowerCase();
  const cleanGloss = String(glossZh || "").trim().toLowerCase();
  return `${cleanLemma}::${cleanGloss}`;
}

export function validateVerifiedEntry(entry, options = {}) {
  const { pendingReviewIds = loadPendingReviewIds(), allowPendingReviewForTests = false } = options;
  const errors = [];
  if (!entry || typeof entry !== "object") {
    return ["Entry must be an object"];
  }
  for (const field of ["id", "lemma", "stressed_lemma", "pos", "gloss_zh", "revision_url", "license_url"]) {
    if (typeof entry[field] !== "string" || !entry[field].trim()) {
      errors.push(`Missing required field: ${field}`);
    }
  }
  if (typeof entry.revision_url === "string" && !entry.revision_url.startsWith("https://ru.wiktionary.org/")) {
    errors.push("revision_url must be an https://ru.wiktionary.org/ URL");
  }
  if (typeof entry.license_url === "string" && !entry.license_url.startsWith("https://creativecommons.org/")) {
    errors.push("license_url must be an https://creativecommons.org/ URL");
  }
  if (!allowPendingReviewForTests && pendingReviewIds.has(entry.id)) {
    errors.push(`Entry ${entry.id} is quarantined in docs/lexicon_review_queue.tsv (pending_linguist_review) and cannot enter production import`);
  }
  return errors;
}

/**
 * Runs an atomic import + deduplication + optional rollback drill on an in-memory lexeme table.
 * If any entry fails validation or `simulateFailureAfter` triggers, all changes roll back cleanly.
 */
export function runImportDrill(existingRows, incomingRows, options = {}) {
  const { simulateFailureAfter = null } = options;
  const snapshot = existingRows.map((row) => ({ ...row }));
  const working = existingRows.map((row) => ({ ...row }));
  const seenKeys = new Set(working.map((row) => normalizeLexemeKey(row.lemma, row.gloss_zh)));
  const seenIDs = new Set(working.map((row) => row.id));

  let inserted = 0;
  let skippedDuplicates = 0;

  try {
    for (let i = 0; i < incomingRows.length; i += 1) {
      if (simulateFailureAfter !== null && i >= simulateFailureAfter) {
        throw new Error(`Simulated write failure at index ${i}`);
      }
      const entry = incomingRows[i];
      const errors = validateVerifiedEntry(entry, options);
      if (errors.length > 0) {
        throw new Error(`Invalid entry at index ${i}: ${errors.join("; ")}`);
      }
      const key = normalizeLexemeKey(entry.lemma, entry.gloss_zh);
      if (seenKeys.has(key) || seenIDs.has(entry.id)) {
        skippedDuplicates += 1;
        continue;
      }
      working.push({ ...entry });
      seenKeys.add(key);
      seenIDs.add(entry.id);
      inserted += 1;
    }

    return {
      committed: true,
      rolledBack: false,
      scope: CORPUS_SCOPE_NOTICE,
      inserted,
      skippedDuplicates,
      totalCount: working.length,
      rows: working
    };
  } catch (error) {
    return {
      committed: false,
      rolledBack: true,
      error: String(error?.message || error),
      scope: CORPUS_SCOPE_NOTICE,
      inserted: 0,
      skippedDuplicates: 0,
      totalCount: snapshot.length,
      rows: snapshot
    };
  }
}
