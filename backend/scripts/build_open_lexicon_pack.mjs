#!/usr/bin/env node
/**
 * build_open_lexicon_pack.mjs
 *
 * Offline, zero-cost, license-compliant builder for Pangyi Russian lexicon packs:
 *   - Bundled core pack (e.g. App/OfflineData/core-lexicon.json, top 3,000–5,000 high-frequency words)
 *   - On-demand downloadable extension packs (with versioned LexiconPackManifest + HTTPS + SHA256)
 *
 * Accepts standard open-licensed inputs:
 *   1) Wiktextract / kaikki.org JSONL (CC BY-SA 4.0) — zh.wiktionary, ru.wiktionary, or en.wiktionary
 *   2) UniMorph Russian TSV (CC BY-SA 3.0) — format: lemma \t form \t features
 *   3) Optional priority word list (one Russian lemma per line, e.g. wordbooks + exam syllabus)
 *
 * Usage (bundled core pack):
 *   node backend/scripts/build_open_lexicon_pack.mjs \
 *     --pack-id ru-core-bundled \
 *     --source zh-wiktionary \
 *     --wiktextract path/to/zhwiktionary-ru.jsonl \
 *     --unimorph path/to/rus.tsv \
 *     --priority-file path/to/priority.txt \
 *     --max-entries 5000 \
 *     --max-examples 2 \
 *     --max-forms 12 \
 *     --out-pack App/OfflineData/core-lexicon.json
 *
 * Usage (on-demand downloadable pack + manifest):
 *   node backend/scripts/build_open_lexicon_pack.mjs \
 *     --pack-id ru-wiktionary-ext \
 *     --version 1 \
 *     --wiktextract path/to/ru.jsonl \
 *     --unimorph path/to/rus.tsv \
 *     --out-pack out/ru-wiktionary-ext-v1.json \
 *     --out-manifest out/manifest.json \
 *     --download-url https://github.com/russianhub/pangyi-ios/releases/download/lexicon-v1/ru-wiktionary-ext-v1.json
 */

import { createHash } from "node:crypto";
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname } from "node:path";

const ACUTE = "\u0301";
const CYRILLIC_VOWELS = /[аеёиоуыэюяАЕЁИОУЫЭЮЯ]/u;
const CYRILLIC_WORD = /^[а-яёА-ЯЁ\u0301-]+$/u;


const POS_ZH_MAP = {
  noun: "名词",
  verb: "动词",
  adj: "形容词",
  adv: "副词",
  pron: "代词",
  prep: "介词",
  conj: "连词",
  num: "数词",
  intj: "感叹词",
  name: "专有名词",
  phrase: "短语",
  particle: "语气词",
  proverb: "谚语",
};

export function localizePOS(pos) {
  const key = String(pos || "").trim().toLowerCase();
  return POS_ZH_MAP[key] || String(pos || "").trim();
}

export function stripAcute(text) {
  return String(text || "").normalize("NFC").replaceAll(ACUTE, "");
}

export function normalizeKey(text) {
  return stripAcute(text).trim().toLowerCase().replaceAll("ё", "е");
}

export function isValidStressedRussian(stressed) {
  if (!stressed || !CYRILLIC_WORD.test(stressed)) return false;
  for (let i = 0; i < stressed.length; i++) {
    if (stressed[i] === ACUTE) {
      if (i === 0 || !CYRILLIC_VOWELS.test(stressed[i - 1])) return false;
    }
  }
  return true;
}

/**
 * Parses a newline-delimited list of priority Russian lemmas.
 * Returns Set<normalizedLemma>.
 */
export function parsePriorityWords(text) {
  const set = new Set();
  for (const raw of String(text || "").split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith("#")) continue;
    const key = normalizeKey(line);
    if (key) set.add(key);
  }
  return set;
}

/**
 * Parses UniMorph TSV lines: `lemma\tform\tfeatures`
 * Returns Map<normalizedLemma, Array<{ surface: string, label: string }>>
 */
export function parseUniMorphTSV(tsvText, maxFormsPerLemma = 24) {
  const formsByLemma = new Map();
  const lines = String(tsvText || "").split(/\r?\n/);
  for (const raw of lines) {
    const line = raw.trim();
    if (!line || line.startsWith("#")) continue;
    const parts = line.split("\t");
    if (parts.length < 3) continue;
    const [lemmaRaw, formRaw, featuresRaw] = parts;
    const key = normalizeKey(lemmaRaw);
    const surface = String(formRaw || "").trim();
    const label = String(featuresRaw || "").trim();
    if (!key || !surface || !label) continue;

    let list = formsByLemma.get(key);
    if (!list) {
      list = [];
      formsByLemma.set(key, list);
    }
    if (list.length < maxFormsPerLemma && !list.some((f) => f.surface === surface && f.label === label)) {
      list.push({ surface, label });
    }
  }
  return formsByLemma;
}

/**
 * Parses Wiktextract / kaikki.org JSONL lines (Russian entries only).
 * Supports zhwiktionary, ruwiktionary, and enwiktionary dumps.
 * Strictly preserves license attribution and drops malformed/non-Russian records.
 */
export function parseWiktextractJSONL(jsonlText, uniMorphMap = new Map(), options = {}) {
  const {
    maxEntries = Infinity,
    maxExamples = 5,
    maxGlosses = 3,
    priorityWords = new Set(),
    skipUnknownPos = false,
    skipFormOf = true,
  } = options;

  const candidates = [];
  const seen = new Set();
  const stats = {
    totalLines: 0,
    accepted: 0,
    truncated: 0,
    skippedNonRussian: 0,
    skippedNoGloss: 0,
    priorityMatched: 0,
    withStress: 0,
    withForms: 0,
    withExamples: 0,
  };

  const lines = String(jsonlText || "").split(/\r?\n/);
  for (const raw of lines) {
    const line = raw.trim();
    if (!line) continue;
    stats.totalLines += 1;
    let obj;
    try {
      obj = JSON.parse(line);
    } catch {
      continue;
    }

    const langCode = String(obj.lang_code || obj.lang || "").toLowerCase();
    if (langCode !== "ru" && langCode !== "russian" && langCode !== "俄语" && langCode !== "俄語") {
      stats.skippedNonRussian += 1;
      continue;
    }

    const lemma = stripAcute(obj.word || "").trim();
    if (!lemma) continue;

    const posRaw = String(obj.pos || "").trim();
    if (skipUnknownPos && (!posRaw || posRaw.toLowerCase() === "unknown")) {
      continue;
    }

    const senses = Array.isArray(obj.senses) ? obj.senses : [];
    if (
      skipFormOf &&
      senses.length > 0 &&
      senses.every((s) => Array.isArray(s.tags) && (s.tags.includes("form-of") || s.tags.includes("alt-of")))
    ) {
      continue;
    }
    const glosses = [];
    const examples = [];
    for (const s of senses) {
      if (Array.isArray(s.glosses)) {
        for (const g of s.glosses) {
          const rawG = String(g || "").replace(/\r?\n+/g, " ").replace(/\s+/g, " ").trim();
          const cleanG = rawG.length > 72 ? rawG.slice(0, 72).trim() + "…" : rawG;
          if (cleanG && !glosses.includes(cleanG)) glosses.push(cleanG);
        }
      }
      if (Array.isArray(s.examples)) {
        for (const ex of s.examples) {
          const text = String(ex.text || "").trim();
          const tr = String(ex.translation || "").trim();
          if (text && examples.length < maxExamples) {
            examples.push(tr ? `${text}\n${tr}` : text);
          }
        }
      }
    }

    if (glosses.length === 0) {
      stats.skippedNoGloss += 1;
      continue;
    }

    // Extract canonical stressed form if present and valid
    let stressed = null;
    if (Array.isArray(obj.forms)) {
      const canon = obj.forms.find(
        (f) => Array.isArray(f.tags) && f.tags.includes("canonical") && typeof f.form === "string"
      );
      if (canon && isValidStressedRussian(canon.form.trim())) {
        stressed = canon.form.trim();
      }
    }
    if (!stressed && typeof obj.word === "string" && obj.word.includes(ACUTE) && isValidStressedRussian(obj.word.trim())) {
      stressed = obj.word.trim();
    }

    const pos = localizePOS(posRaw);
    const glossJoined = glosses.slice(0, maxGlosses).join("；");
    const key = normalizeKey(lemma);
    const dedupKey = `${stressed || key}|${pos}|${glossJoined.slice(0, 24)}`;
    if (seen.has(dedupKey)) continue;
    seen.add(dedupKey);

    const morphForms = uniMorphMap.get(key) || [];
    const isPriority = priorityWords.has(key);
    const qualityScore =
      (isPriority ? 100 : 0) +
      (stressed ? 20 : 0) +
      (morphForms.length > 0 ? 10 : 0) +
      (examples.length > 0 ? 5 : 0);

    candidates.push({
      order: candidates.length,
      qualityScore,
      isPriority,
      hasStress: Boolean(stressed),
      hasForms: morphForms.length > 0,
      hasExamples: examples.length > 0,
      entry: {
        lemma,
        stress: stressed,
        pos,
        gloss: pos ? `${pos} · ${glossJoined}` : glossJoined,
        forms: morphForms.length > 0 ? morphForms : undefined,
        examples: examples.length > 0 ? examples : undefined,
      },
      key,
    });
  }

  let selected = candidates;
  if (Number.isFinite(maxEntries) && maxEntries > 0 && candidates.length > maxEntries) {
    selected = [...candidates]
      .sort((a, b) => (b.qualityScore !== a.qualityScore ? b.qualityScore - a.qualityScore : a.order - b.order))
      .slice(0, maxEntries)
      .sort((a, b) => a.order - b.order);
    stats.truncated = candidates.length - selected.length;
  }

  const entries = selected.map((item, idx) => {
    if (item.isPriority) stats.priorityMatched += 1;
    if (item.hasStress) stats.withStress += 1;
    if (item.hasForms) stats.withForms += 1;
    if (item.hasExamples) stats.withExamples += 1;
    return {
      id: `open-${idx + 1}-${item.key}`,
      ...item.entry,
    };
  });
  stats.accepted = entries.length;

  return { entries, stats };
}

export function buildPackPayload({
  packId,
  version,
  license,
  licenseURL,
  attribution,
  entries,
}) {
  if (!licenseURL.startsWith("https://")) {
    throw new Error("licenseURL must use https://");
  }
  const packPayload = {
    schemaVersion: 1,
    packId,
    version,
    license,
    licenseURL,
    attribution,
    entryCount: entries.length,
    entries,
  };
  const packJSON = JSON.stringify(packPayload);
  const packBuf = Buffer.from(packJSON, "utf8");
  const sha256 = createHash("sha256").update(packBuf).digest("hex");
  return { packPayload, packJSON, sha256, byteSize: packBuf.byteLength };
}

export function buildPackAndManifest({
  packId,
  titleZh,
  titleRu,
  version,
  license,
  licenseURL,
  attribution,
  downloadURL,
  entries,
  updatedAt = new Date().toISOString().slice(0, 10),
}) {
  if (!downloadURL.startsWith("https://")) {
    throw new Error("downloadURL must use https://");
  }
  const { packJSON, sha256, byteSize } = buildPackPayload({
    packId,
    version,
    license,
    licenseURL,
    attribution,
    entries,
  });

  const manifest = {
    schemaVersion: 1,
    updatedAt,
    packs: [
      {
        id: packId,
        titleZh,
        titleRu,
        version,
        license,
        licenseURL,
        attribution,
        downloadURL,
        byteSize,
        sha256,
        entryCount: entries.length,
      },
    ],
  };

  return { packJSON, manifest, sha256, byteSize };
}

function sourceAttribution(source, hasUniMorph) {
  const base =
    source === "zh-wiktionary"
      ? "Chinese Wiktionary via Wiktextract / kaikki.org (CC BY-SA 4.0)"
      : source === "ru-wiktionary"
        ? "Russian Wiktionary via Wiktextract / kaikki.org (CC BY-SA 4.0)"
        : "Wiktionary via Wiktextract (CC BY-SA 4.0)";
  return hasUniMorph ? `${base} & UniMorph Russian (CC BY-SA 3.0)` : base;
}

function parseArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i++) {
    if (argv[i].startsWith("--") && i + 1 < argv.length) {
      args[argv[i].slice(2)] = argv[i + 1];
      i += 1;
    }
  }
  return args;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const args = parseArgs(process.argv.slice(2));
  if (!args.wiktextract || !args["out-pack"]) {
    console.error("Missing required flags: --wiktextract --out-pack");
    process.exit(1);
  }
  const wantsManifest = Boolean(args["out-manifest"] || args["download-url"]);
  if (wantsManifest && (!args["out-manifest"] || !args["download-url"])) {
    console.error("Both --out-manifest and --download-url are required when generating a manifest.");
    process.exit(1);
  }

  const maxForms = args["max-forms"] ? Number(args["max-forms"]) : 24;
  const maxExamples = args["max-examples"] ? Number(args["max-examples"]) : 5;
  const maxEntries = args["max-entries"] ? Number(args["max-entries"]) : Infinity;

  const uniMorphText = args.unimorph ? readFileSync(args.unimorph, "utf8") : "";
  const uniMorphMap = parseUniMorphTSV(uniMorphText, maxForms);
  const priorityWords = args["priority-file"] ? parsePriorityWords(readFileSync(args["priority-file"], "utf8")) : new Set();

  const skipUnknownPos = args["skip-unknown-pos"] === "true" || args["skip-unknown-pos"] === "1";
  const { entries, stats } = parseWiktextractJSONL(readFileSync(args.wiktextract, "utf8"), uniMorphMap, {
    maxEntries,
    maxExamples,
    priorityWords,
    skipUnknownPos,
  });

  const license = args.unimorph ? "CC BY-SA 4.0 / CC BY-SA 3.0" : "CC BY-SA 4.0";
  const licenseURL = "https://creativecommons.org/licenses/by-sa/4.0/";
  const attribution = sourceAttribution(args.source || "wiktionary", Boolean(args.unimorph));
  const packId = args["pack-id"] || (wantsManifest ? "ru-wiktionary-core" : "ru-core-bundled");
  const version = Number(args.version || 1);

  mkdirSync(dirname(args["out-pack"]), { recursive: true });

  if (wantsManifest) {
    const built = buildPackAndManifest({
      packId,
      titleZh: args["title-zh"] || "维基词典 + UniMorph 俄语扩展词库",
      titleRu: args["title-ru"] || "Расширенный словарь (Wiktionary + UniMorph)",
      version,
      license,
      licenseURL,
      attribution,
      downloadURL: args["download-url"],
      entries,
    });
    mkdirSync(dirname(args["out-manifest"]), { recursive: true });
    writeFileSync(args["out-pack"], built.packJSON, "utf8");
    writeFileSync(args["out-manifest"], JSON.stringify(built.manifest, null, 2) + "\n", "utf8");
    console.log(JSON.stringify({ mode: "extension", stats, byteSize: built.byteSize, sha256: built.sha256 }, null, 2));
  } else {
    const built = buildPackPayload({
      packId,
      version,
      license,
      licenseURL,
      attribution,
      entries,
    });
    writeFileSync(args["out-pack"], built.packJSON, "utf8");
    console.log(JSON.stringify({ mode: "bundled-core", stats, byteSize: built.byteSize, sha256: built.sha256 }, null, 2));
  }
}
