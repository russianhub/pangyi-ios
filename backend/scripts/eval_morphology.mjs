import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { handleRequest } from "../src/worker.mjs";
import { foldYo, normalizeRussian } from "../src/disambiguator.mjs";

const [headerLine, ...lines] = readFileSync(new URL("../../docs/morphology-cases.tsv", import.meta.url), "utf8")
  .trimEnd().split(/\r?\n/);
const header = headerLine.split("\t");
const fields = ["id", "context", "form", "expected_lemma", "expected_analysis", "expected_stress"];
if (header.length !== fields.length || fields.some((field) => !header.includes(field))) {
  throw new Error("Unexpected morphology TSV header");
}
const rows = lines.filter(Boolean).map((line) => {
  const cols = line.split("\t");
  if (cols.length !== header.length || cols.some((value) => !value.trim())) {
    throw new Error("Invalid morphology TSV row: " + (cols[0] || "(no ID)"));
  }
  return Object.fromEntries(header.map((field, index) => [field, cols[index]]));
});

const db = new DatabaseSync(":memory:");
db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
db.exec(readFileSync(new URL("../seed_verified.sql", import.meta.url), "utf8"));
db.exec(readFileSync(new URL("../tests/fixtures/lexicon_review_queue_fixture.sql", import.meta.url), "utf8"));

const hasForm = db.prepare("SELECT 1 FROM word_forms WHERE folded_surface = ? LIMIT 1");
const coveredInSeed = rows.filter((row) => hasForm.get(foldYo(normalizeRussian(row.form)))).length;
const env = {
  DAILY_LOOKUP_LIMIT: "1000",
  DB: {
    prepare(sql) {
      const statement = db.prepare(sql);
      return {
        bind(...values) {
          const params = Object.fromEntries(values.map((value, index) => ["?" + (index + 1), value]));
          return {
            run: () => ({ meta: { changes: statement.run(params).changes } }),
            all: () => ({ results: statement.all(params) }),
          };
        },
      };
    },
  },
};

let lemmaTop1 = 0;
let stressTop1 = 0;
let analysisTop1 = 0;
for (const row of rows) {
  const request = new Request("https://eval.invalid/v1/lookup", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ query: row.form, context: row.context }),
  });
  const response = await handleRequest(request, env);
  if (!response.ok) throw new Error("Morphology row " + row.id + " returned HTTP " + response.status);
  const { entries } = await response.json();
  const top = entries[0];
  if (top?.lemma === row.expected_lemma) lemmaTop1 += 1;
  if (top?.stress === row.expected_stress) stressTop1 += 1;
  const analysis = row.expected_analysis.split("；");
  const expectedLabel = analysis.pop();
  const matchesSense = analysis.every((sense) => top?.gloss.includes(sense.replace(/义$/, "")));
  const matchesAnalysis = matchesSense && top?.forms?.some((form) => form.label === expectedLabel);
  if (matchesAnalysis) analysisTop1 += 1;
  if (top?.lemma !== row.expected_lemma || top?.stress !== row.expected_stress || !matchesAnalysis) {
    console.error("Morphology mismatch for " + row.id);
  }
}
db.close();

console.log([
  "MORPHOLOGY_TSV_ROWS=" + rows.length,
  "SEED_COVERED=" + coveredInSeed + "/" + rows.length,
].join(" "));
console.log([
  "LEMMA_TOP1=" + lemmaTop1 + "/" + rows.length,
  "STRESS_TOP1=" + stressTop1 + "/" + rows.length,
  "ANALYSIS_TOP1=" + analysisTop1 + "/" + rows.length,
].join(" "));

if (new Set(rows.map(row => row.id)).size !== rows.length || rows.length < 15 ||
    [coveredInSeed, lemmaTop1, stressTop1, analysisTop1].some(count => count !== rows.length)) {
  throw new Error("Expected complete coverage of at least 15 unique morphology cases");
}
