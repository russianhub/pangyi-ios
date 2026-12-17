#!/usr/bin/env node
/**
 * build_open_lexicon_pack.mjs
 *
 * Offline, zero-cost, license-compliant builder for on-demand Pangyi Russian lexicon packs.
 * Accepts standard open-licensed inputs:
 *   1) Wiktextract / kaikki.org JSONL (CC BY-SA 4.0)
 *   2) UniMorph Russian TSV (CC BY-SA 3.0) — format: lemma \t form \t features
 *
 * Outputs:
 *   - Compact, deduplicated JSON lexicon pack (with U+0301 stress validation & coverage report)
 *   - Versioned LexiconPackManifest JSON (schemaVersion: 1, HTTPS URL, byteSize, 64-hex SHA256, attribution)
 *
 * Usage:
 *   node backend/scripts/build_open_lexicon_pack.mjs \
 *     --pack-id ru-wiktionary-core \
 *     --version 1 \
 *     --wiktextract path/to/ru.jsonl \
 *     --unimorph path/to/rus.tsv \
 *     --out-pack out/ru-wiktionary-core-v1.json \
 *     --out-manifest out/manifest.json \
 *     --download-url https://github.com/russianhub/pangyi-ios/releases/download/lexicon-v1/ru-wiktionary-core-v1.json
 */

import { createHash } from "node:crypto";
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname } from "node:path";

const ACUTE = "\u0301";
const CYRILLIC_VOWELS = /[аеёиоуыэюяАЕЁИОУЫЭЮЯ]/u;
const CYRILLIC_WORD = /^[а-яёА-ЯЁ\u0301-]+$/u;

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
 * Strictly preserves license attribution and drops malformed/non-Russian records.
 */
export function parseWiktextractJSONL(jsonlText, uniMorphMap = new Map()) {
  const entries = [];
  const seen = new Set();
  const stats = {
    totalLines: 0,
    accepted: 0,
    skippedNonRussian: 0,
    skippedNoGloss: 0,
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
    if (langCode !== "ru" && langCode !== "russian") {
      stats.skippedNonRussian += 1;
      continue;
    }

    const lemma = stripAcute(obj.word || "").trim();
    if (!lemma) continue;

    const senses = Array.isArray(obj.senses) ? obj.senses : [];
    const glosses = [];
    const examples = [];
    for (const s of senses) {
      if (Array.isArray(s.glosses)) {
        for (const g of s.glosses) {
          const cleanG = String(g || "").trim();
          if (cleanG && !glosses.includes(cleanG)) glosses.push(cleanG);
        }
      }
      if (Array.isArray(s.examples)) {
        for (const ex of s.examples) {
          const text = String(ex.text || "").trim();
          const tr = String(ex.translation || "").trim();
          if (text && examples.length < 5) {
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

    const pos = String(obj.pos || "").trim();
    const glossJoined = glosses.slice(0, 3).join("；");
    const dedupKey = `${stressed || normalizeKey(lemma)}|${pos}|${glossJoined.slice(0, 24)}`;
    if (seen.has(dedupKey)) continue;
    seen.add(dedupKey);

    const key = normalizeKey(lemma);
    const morphForms = uniMorphMap.get(key) || [];

    if (stressed) stats.withStress += 1;
    if (morphForms.length > 0) stats.withForms += 1;
    if (examples.length > 0) stats.withExamples += 1;

    entries.push({
      id: `open-${entries.length + 1}-${key}`,
      lemma,
      stress: stressed,
      pos,
      gloss: pos ? `${pos} · ${glossJoined}` : glossJoined,
      forms: morphForms.length > 0 ? morphForms : undefined,
      examples: examples.length > 0 ? examples : undefined,
    });
    stats.accepted += 1;
  }

  return { entries, stats };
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
        byteSize: packBuf.byteLength,
        sha256,
        entryCount: entries.length,
      },
    ],
  };

  return { packJSON, manifest, sha256, byteSize: packBuf.byteLength };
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
  if (!args.wiktextract || !args["out-pack"] || !args["out-manifest"] || !args["download-url"]) {
    console.error("Missing required flags: --wiktextract --out-pack --out-manifest --download-url");
    process.exit(1);
  }
  const uniMorphText = args.unimorph ? readFileSync(args.unimorph, "utf8") : "";
  const uniMorphMap = parseUniMorphTSV(uniMorphText);
  const { entries, stats } = parseWiktextractJSONL(readFileSync(args.wiktextract, "utf8"), uniMorphMap);

  const built = buildPackAndManifest({
    packId: args["pack-id"] || "ru-wiktionary-core",
    titleZh: args["title-zh"] || "维基词典 + UniMorph 俄语扩展词库",
    titleRu: args["title-ru"] || "Расширенный словарь (Wiktionary + UniMorph)",
    version: Number(args.version || 1),
    license: args.unimorph ? "CC BY-SA 4.0 / CC BY-SA 3.0" : "CC BY-SA 4.0",
    licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
    attribution: args.unimorph
      ? "Wiktionary via Wiktextract (CC BY-SA 4.0) & UniMorph Russian (CC BY-SA 3.0)"
      : "Wiktionary via Wiktextract (CC BY-SA 4.0)",
    downloadURL: args["download-url"],
    entries,
  });

  mkdirSync(dirname(args["out-pack"]), { recursive: true });
  mkdirSync(dirname(args["out-manifest"]), { recursive: true });
  writeFileSync(args["out-pack"], built.packJSON, "utf8");
  writeFileSync(args["out-manifest"], JSON.stringify(built.manifest, null, 2) + "\n", "utf8");
  console.log(JSON.stringify({ stats, byteSize: built.byteSize, sha256: built.sha256 }, null, 2));
}
