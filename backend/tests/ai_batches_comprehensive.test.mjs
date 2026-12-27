import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import {
  validateContentLicense,
  filterActiveCatalog,
  sanitizeDiagnosticEvent,
} from "../src/content_governance_engine.mjs";
import {
  computeQuoteTotals,
  maskEmailAndPhone,
  scanContractDateConflicts,
} from "../src/business_quote_engine.mjs";
import {
  RUSSIAN_ALPHABET_33,
  classifyRussianLetter,
  selectNumeralNounForm,
  disambiguateHomograph,
} from "../src/russian_basics_engine.mjs";

const CYRILLIC_VOWELS = new Set([..."аеёиоуыэюяАЕЁИОУЫЭЮЯ"]);

test("D03/D04/D08/H07: pro-terminology.json has 40 terms, 8 word families, 10 collocations & valid U+0301", () => {
  const filePath = path.resolve(process.cwd(), "backend/data/pro-terminology.json");
  const raw = fs.readFileSync(filePath, "utf8");
  for (let i = 0; i < raw.length; i++) {
    if (raw[i] === "\u0301") {
      const prev = raw[i - 1];
      assert.ok(CYRILLIC_VOWELS.has(prev), `Invalid U+0301 after '${prev}' in pro-terminology.json`);
    }
  }
  const data = JSON.parse(raw);
  assert.equal(data.domains.length, 4);
  const totalTerms = data.domains.reduce((sum, d) => sum + d.terms.length, 0);
  assert.equal(totalTerms, 40);
  assert.equal(data.wordFamilies.length, 8);
  assert.equal(data.collocations.length, 10);
});

test("D08/I04/I06: license gating, withdrawal filtering & telemetry PII stripping", () => {
  assert.equal(
    validateContentLicense({
      id: "pack_01",
      author: "Pangyi Team",
      source: "original",
      license: "pangyi-original-v1",
      scopes: ["online_display"],
      expiresAt: "2028-01-01T00:00:00Z",
    }, "2026-12-27T00:00:00Z").approved,
    true
  );
  const expired = validateContentLicense({
    id: "pack_02",
    author: "X",
    source: "Y",
    license: "",
    scopes: [],
    expiresAt: "2025-01-01T00:00:00Z",
  }, "2026-12-27T00:00:00Z");
  assert.equal(expired.approved, false);
  assert.ok(expired.errors.includes("missing_license"));
  assert.ok(expired.errors.includes("license_expired"));

  const active = filterActiveCatalog([{ id: "a" }, { id: "b" }, { id: "c" }], ["b"]);
  assert.deepEqual(active.map((x) => x.id), ["a", "c"]);

  const sanitized = sanitizeDiagnosticEvent({
    route: "/v1/translate",
    status: 200,
    durationMs: 142,
    sourceText: "我的密码是123456",
    email: "user@example.com",
    token: "secret_token_abc",
  });
  assert.equal(sanitized.route, "/v1/translate");
  assert.equal(sanitized.status, 200);
  assert.equal(sanitized.sourceText, undefined);
  assert.equal(sanitized.email, undefined);
  assert.equal(sanitized.token, undefined);
});

test("G01/G02/G03: exact decimal quote totals, mixed-currency isolation, PII masking & contract conflict scan", () => {
  const quote = computeQuoteTotals([
    { sku: "A-019", qty: 3, unitPrice: "120", currency: "RUB", statedSubtotal: "360" },
    { sku: "B-002", qty: 2, unitPrice: "15,50", currency: "CNY", statedSubtotal: "30" },
    { sku: "C-003", qty: 1, unitPrice: "99", currency: "" },
  ]);
  assert.equal(quote.totalsByCurrency.RUB, "360");
  assert.equal(quote.totalsByCurrency.CNY, "31");
  assert.equal(quote.mixedCurrencies, true);
  assert.deepEqual(quote.missingCurrencyLines, [3]);
  assert.equal(quote.mismatches.length, 1);
  assert.equal(quote.mismatches[0].delta, "1");

  const masked = maskEmailAndPhone("Contact sales@example.com or +7 999 123 45 67");
  assert.equal(masked, "Contact [EMAIL] or [PHONE]");

  const conflicts = scanContractDateConflicts([
    { id: "c1", ru: "Оплата в течение 15 рабочих дней.", zh: "须在 10 日内付款。" },
  ]);
  assert.ok(conflicts.some((c) => c.kind === "day_count_mismatch"));
  assert.ok(conflicts.some((c) => c.kind === "workday_calendar_ambiguity"));
});

test("C01/C04/D01: 33 alphabet letters, numeral teen override & homograph disambiguation", () => {
  assert.equal(RUSSIAN_ALPHABET_33.length, 33);
  assert.equal(classifyRussianLetter("а"), "vowel");
  assert.equal(classifyRussianLetter("ё"), "vowel");
  assert.equal(classifyRussianLetter("ь"), "sign");
  assert.equal(classifyRussianLetter("б"), "consonant");

  const forms = ["книга", "книги", "книг"];
  assert.equal(selectNumeralNounForm(1, forms), "книга");
  assert.equal(selectNumeralNounForm(2, forms), "книги");
  assert.equal(selectNumeralNounForm(5, forms), "книг");
  assert.equal(selectNumeralNounForm(11, forms), "книг");
  assert.equal(selectNumeralNounForm(14, forms), "книг");
  assert.equal(selectNumeralNounForm(21, forms), "книга");
  assert.equal(selectNumeralNounForm(22, forms), "книги");

  assert.equal(disambiguateHomograph("замок", "башни замка").selected.stressed, "за́мок");
  assert.equal(disambiguateHomograph("замок", "вставить ключ в замок").selected.stressed, "замо́к");
  assert.equal(disambiguateHomograph("замок", "").ambiguous, true);
  assert.equal(disambiguateHomograph("стали", "из стали").selected.meaningZh.includes("钢材"), true);
});
