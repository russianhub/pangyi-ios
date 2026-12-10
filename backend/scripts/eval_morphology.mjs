import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { handleRequest } from "../src/worker.mjs";
import { foldYo, normalizeRussian } from "../src/disambiguator.mjs";

const benchmark = [
  { query: "врачу", context: "Мне нужно записаться к врачу.", expectedLemma: "врач", expectedStress: "врачу́" },
  { query: "стали", context: "Они стали студентами ИГУ.", expectedLemma: "стать", expectedStress: "ста́ли" },
  { query: "стали", context: "Эта деталь сделана из прочной стали.", expectedLemma: "сталь", expectedStress: "ста́ли" },
  { query: "пила", context: "Она пила горячий чай.", expectedLemma: "пить", expectedStress: "пила́" },
  { query: "пила", context: "Острая пила лежит в сарае.", expectedLemma: "пила", expectedStress: "пила́" },
  { query: "замок", context: "Замок сломался, нужен ключ.", expectedLemma: "замок", expectedStress: "замо́к" },
  { query: "замок", context: "Мы посетили старинный замок.", expectedLemma: "замок", expectedStress: "за́мок" },
  { query: "окна", context: "Стол стоит у окна.", expectedLemma: "окно", expectedStress: "окна́" },
  { query: "окна", context: "Большие окна выходят во двор.", expectedLemma: "окно", expectedStress: "о́кна" }
];

const [headerLine, ...lines] = readFileSync(new URL("../../docs/morphology-cases.tsv", import.meta.url), "utf8")
  .trimEnd().split(/\r?\n/);
const header = headerLine.split("\t");
const formIndex = header.indexOf("form");
if (formIndex < 0) throw new Error("Morphology TSV is missing the form column");
const rows = lines.filter(Boolean).map((line) => {
  const cols = line.split("\t");
  if (cols.length !== header.length || !cols[formIndex]?.trim()) {
    throw new Error("Invalid morphology TSV row: " + (cols[0] || "(no ID)"));
  }
  return cols;
});

const db = new DatabaseSync(":memory:");
db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
db.exec(readFileSync(new URL("../seed_verified.sql", import.meta.url), "utf8"));

const hasForm = db.prepare("SELECT 1 FROM word_forms WHERE folded_surface = ? LIMIT 1");
const coveredInSeed = rows.filter((cols) => hasForm.get(foldYo(normalizeRussian(cols[formIndex])))).length;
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

let top1Correct = 0;
let accentCorrect = 0;
for (const item of benchmark) {
  const request = new Request("https://eval.invalid/v1/lookup", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ query: item.query, context: item.context }),
  });
  const response = await handleRequest(request, env);
  if (!response.ok) throw new Error("Lookup benchmark returned HTTP " + response.status);
  const { entries } = await response.json();
  if (entries[0]?.lemma === item.expectedLemma) top1Correct += 1;
  if (entries[0]?.stress === item.expectedStress) accentCorrect += 1;
}
db.close();

console.log([
  "MORPHOLOGY_TSV_ROWS=" + rows.length,
  "HEADER_COLS=" + header.length,
  "SEED_COVERED=" + coveredInSeed + "/" + rows.length,
  "DISAMBIGUATION_TOP1=" + top1Correct + "/" + benchmark.length,
  "ACCENT_TOP1=" + accentCorrect + "/" + benchmark.length,
].join(" "));
