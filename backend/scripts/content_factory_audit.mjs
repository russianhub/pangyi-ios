import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const CYRILLIC_VOWELS = new Set(["а", "е", "ё", "и", "о", "у", "ы", "э", "ю", "я", "А", "Е", "Ё", "И", "О", "У", "Ы", "Э", "Ю", "Я"]);

function collectStrings(node, out = []) {
  if (typeof node === "string") out.push(node);
  else if (Array.isArray(node)) node.forEach((v) => collectStrings(v, out));
  else if (node && typeof node === "object") Object.values(node).forEach((v) => collectStrings(v, out));
  return out;
}

export function auditContentDirectory(dataDir = "backend/data") {
  const files = readdirSync(dataDir).filter((f) => f.endsWith(".json")).sort();
  const report = [];
  const errors = [];

  for (const file of files) {
    const fullPath = join(dataDir, file);
    let parsed;
    try {
      parsed = JSON.parse(readFileSync(fullPath, "utf8"));
    } catch (err) {
      errors.push(`${file}: invalid JSON (${err.message})`);
      continue;
    }

    const strings = collectStrings(parsed);
    let accentCount = 0;
    let invalidAccents = 0;
    for (const s of strings) {
      for (let i = 0; i < s.length; i += 1) {
        if (s[i] === "\u0301") {
          accentCount += 1;
          const prev = i > 0 ? s[i - 1] : "";
          if (!CYRILLIC_VOWELS.has(prev)) {
            invalidAccents += 1;
          }
        }
      }
    }
    if (invalidAccents > 0) {
      errors.push(`${file}: ${invalidAccents} stress mark(s) not attached to a Cyrillic vowel`);
    }

    const topKeys = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? Object.keys(parsed) : [];
    report.push({
      file,
      version: parsed?.version ?? null,
      stringCount: strings.length,
      accentCount,
      topKeys
    });
  }

  return { fileCount: files.length, report, errors };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const result = auditContentDirectory();
  console.log(`Content Factory Audit: ${result.fileCount} JSON datasets scanned, ${result.errors.length} error(s).`);
  for (const row of result.report) {
    console.log(`  - ${row.file}: v=${row.version}, strings=${row.stringCount}, accents=${row.accentCount}`);
  }
  if (result.errors.length > 0) {
    console.error("Errors:\n" + result.errors.join("\n"));
    process.exit(1);
  }
}
