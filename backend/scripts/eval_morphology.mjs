import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { handleRequest } from "../src/worker.mjs";
import { foldYo, normalizeRussian } from "../src/disambiguator.mjs";

const [headerLine, ...lines] = readFileSync(new URL("../../docs/morphology-cases.tsv", import.meta.url), "utf8")
  .trimEnd()
  .split(/\r?\n/);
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

const reviewQueueLines = readFileSync(new URL("../../docs/lexicon_review_queue.tsv", import.meta.url), "utf8")
  .trimEnd()
  .split(/\r?\n/)
  .slice(1)
  .filter(Boolean);
const pendingReviewLemmas = new Set(
  reviewQueueLines.map((line) => line.split("\t")[1]?.trim()).filter(Boolean)
);

const schemaSql = readFileSync(new URL("../schema.sql", import.meta.url), "utf8");
const prodSeedSql = readFileSync(new URL("../seed_verified.sql", import.meta.url), "utf8");
const testFixtureSql = readFileSync(
  new URL("../tests/fixtures/lexicon_review_queue_fixture.sql", import.meta.url),
  "utf8"
);

async function runEvalPass(label, includeTestFixture) {
  const db = new DatabaseSync(":memory:");
  db.exec(schemaSql);
  db.exec(prodSeedSql);
  if (includeTestFixture) {
    db.exec(testFixtureSql);
  }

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
  const missedIds = [];

  for (const row of rows) {
    const request = new Request("https://eval.invalid/v1/lookup", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ query: row.form, context: row.context }),
    });
    const response = await handleRequest(request, env);
    if (!response.ok) throw new Error(`[${label}] Morphology row ${row.id} returned HTTP ${response.status}`);
    const { entries } = await response.json();
    const top = entries[0];
    const lemmaOk = top?.lemma === row.expected_lemma;
    const stressOk = top?.stress === row.expected_stress;
    if (lemmaOk) lemmaTop1 += 1;
    if (stressOk) stressTop1 += 1;
    const analysis = row.expected_analysis.split("；");
    const expectedLabel = analysis.pop();
    const matchesSense = analysis.every((sense) => top?.gloss?.includes(sense.replace(/义$/, "")));
    const matchesAnalysis = Boolean(matchesSense && top?.forms?.some((form) => form.label === expectedLabel));
    if (matchesAnalysis) analysisTop1 += 1;
    if (!lemmaOk || !stressOk || !matchesAnalysis) {
      missedIds.push(row.id);
    }
  }
  db.close();

  return {
    label,
    total: rows.length,
    coveredInSeed,
    lemmaTop1,
    stressTop1,
    analysisTop1,
    missedIds,
  };
}

const prod = await runEvalPass("PRODUCTION_SEED_ONLY", false);
const testExt = await runEvalPass("TEST_EXTENSION_FIXTURE", true);

console.log("=== [1] PRODUCTION SEED ONLY (seed_verified.sql; unreviewed entries excluded) ===");
console.log([
  "MORPHOLOGY_TSV_ROWS=" + prod.total,
  "PROD_SEED_COVERED=" + prod.coveredInSeed + "/" + prod.total,
  "PROD_LEMMA_TOP1=" + prod.lemmaTop1 + "/" + prod.total,
  "PROD_STRESS_TOP1=" + prod.stressTop1 + "/" + prod.total,
  "PROD_ANALYSIS_TOP1=" + prod.analysisTop1 + "/" + prod.total,
  "PROD_MISSED_IDS=" + (prod.missedIds.length ? prod.missedIds.join(",") : "none"),
].join(" "));

console.log("=== [2] TEST EXTENSION FIXTURE (seed_verified.sql + lexicon_review_queue_fixture.sql; NOT for production release) ===");
console.log([
  "MORPHOLOGY_TSV_ROWS=" + testExt.total,
  "TEST_EXT_SEED_COVERED=" + testExt.coveredInSeed + "/" + testExt.total,
  "TEST_EXT_LEMMA_TOP1=" + testExt.lemmaTop1 + "/" + testExt.total,
  "TEST_EXT_STRESS_TOP1=" + testExt.stressTop1 + "/" + testExt.total,
  "TEST_EXT_ANALYSIS_TOP1=" + testExt.analysisTop1 + "/" + testExt.total,
  "TEST_EXT_MISSED_IDS=" + (testExt.missedIds.length ? testExt.missedIds.join(",") : "none"),
].join(" "));

// Validate that production misses ONLY known pending-review lemmas (zero silent regressions, zero false 100% claim)
const expectedProdMissIds = rows
  .filter((r) => pendingReviewLemmas.has(r.expected_lemma))
  .map((r) => r.id);
const unexpectedProdMisses = prod.missedIds.filter((id) => !expectedProdMissIds.includes(id));

if (new Set(rows.map((r) => r.id)).size !== rows.length || rows.length < 15) {
  throw new Error("Expected unique morphology cases >= 15");
}
if (unexpectedProdMisses.length > 0) {
  throw new Error("Unexpected production seed misses outside pending review queue: " + unexpectedProdMisses.join(","));
}
if ([testExt.coveredInSeed, testExt.lemmaTop1, testExt.stressTop1, testExt.analysisTop1].some((c) => c !== rows.length)) {
  throw new Error("Expected 100% coverage in TEST_EXTENSION_FIXTURE mode; missed: " + testExt.missedIds.join(","));
}
