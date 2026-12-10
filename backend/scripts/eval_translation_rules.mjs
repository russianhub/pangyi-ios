import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

export function evaluateTranslationCandidate({ sourceText, candidateText, targetLang }) {
  const issues = [];
  const trimmed = (candidateText ?? "").trim();
  if (!trimmed) return { pass: false, issues: ["empty_translation"] };

  const sourceDigits = sourceText.match(/\d+/g) ?? [];
  const candidateDigits = new Map();
  for (const number of trimmed.match(/\d+/g) ?? []) {
    candidateDigits.set(number, (candidateDigits.get(number) ?? 0) + 1);
  }
  for (const number of sourceDigits) {
    const count = candidateDigits.get(number) ?? 0;
    if (count === 0) {
      issues.push("missing_number:" + number);
    } else {
      candidateDigits.set(number, count - 1);
    }
  }

  if (targetLang === "ru" && !/[а-яА-ЯёЁ]/.test(trimmed)) {
    issues.push("missing_cyrillic_output");
  }
  if (targetLang === "zh-Hans" && !/\p{Script=Han}/u.test(trimmed)) {
    issues.push("missing_chinese_output");
  }

  const ratio = trimmed.length / Math.max(1, sourceText.trim().length);
  if (ratio < 0.15 || ratio > 6.0) {
    issues.push("abnormal_length_ratio:" + ratio.toFixed(2));
  }
  return { pass: issues.length === 0, issues };
}

function evaluateCorpus() {
  const [headerLine, ...lines] = readFileSync(new URL("../../docs/translation-corpus.tsv", import.meta.url), "utf8")
    .trimEnd().split(/\r?\n/);
  const header = headerLine.split("\t");
  const fields = ["id", "category", "source_language", "target_language", "source", "reference"];
  if (header.length !== fields.length || fields.some((key) => !header.includes(key))) {
    throw new Error("Unexpected translation corpus header");
  }
  const entries = lines.filter(Boolean);
  const ids = new Set();
  let over300Limit = 0;
  let gatePass = 0;
  for (const line of entries) {
    const cols = line.split("\t");
    const row = Object.fromEntries(header.map((key, index) => [key, cols[index]]));
    const { id, source_language: sourceLang, target_language: targetLang, source, reference } = row;
    if (cols.length !== header.length || fields.some((key) => !row[key]?.trim()) || ids.has(id)
        || !["ru", "zh-Hans"].includes(sourceLang) || !["ru", "zh-Hans"].includes(targetLang)
        || sourceLang === targetLang) {
      throw new Error("Invalid translation corpus row: " + (id || "(no ID)"));
    }
    ids.add(id);
    if ([...source.trim()].length > 300) over300Limit += 1;
    if (evaluateTranslationCandidate({ sourceText: source, candidateText: reference, targetLang }).pass) {
      gatePass += 1;
    }
  }
  console.log([
    "CORPUS_TOTAL=" + entries.length,
    "HEADER_COLS=" + header.length,
    "OVER_300_SCALARS=" + over300Limit,
    "REFERENCE_GATE_PASS=" + gatePass + "/" + entries.length,
  ].join(" "));
}

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  evaluateCorpus();
}
