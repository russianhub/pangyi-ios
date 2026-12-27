import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { isSafeForPublicTranslationCache } from "../src/worker.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DATA_PATH = path.resolve(__dirname, "../data/trade-workbench.json");

const CYR_VOWELS = new Set("аеёиоуыэюяАЕЁИОУЫЭЮЯ".split(""));
const ACUTE = "\u0301";

function loadPack() {
  return JSON.parse(fs.readFileSync(DATA_PATH, "utf-8"));
}

test("Stage 45 trade-workbench.json meets volume floors and unique ID constraints", () => {
  const pack = loadPack();
  assert.equal(pack.module, "stage45_trade_workbench");
  assert.ok(pack.privacyNotice.includes("BYPASS-PRIVATE"));
  assert.ok(pack.legalNotice.includes("不构成正式法律意见"));

  assert.ok(Array.isArray(pack.terms) && pack.terms.length >= 80, `terms=${pack.terms?.length}`);
  assert.ok(Array.isArray(pack.templates) && pack.templates.length >= 24, `templates=${pack.templates?.length}`);
  assert.ok(Array.isArray(pack.riskRules) && pack.riskRules.length >= 12, `riskRules=${pack.riskRules?.length}`);

  const termIds = new Set(pack.terms.map((t) => t.id));
  const tplIds = new Set(pack.templates.map((t) => t.id));
  const ruleIds = new Set(pack.riskRules.map((r) => r.id));
  assert.equal(termIds.size, pack.terms.length, "duplicate term ID");
  assert.equal(tplIds.size, pack.templates.length, "duplicate template ID");
  assert.equal(ruleIds.size, pack.riskRules.length, "duplicate riskRule ID");

  // All 6 template scenarios covered
  const tplCats = new Set(pack.templates.map((t) => t.category));
  for (const required of ["outreach", "quote", "payment", "logistics", "claim", "tradefair"]) {
    assert.ok(tplCats.has(required), `missing template category: ${required}`);
  }
});

test("Stage 45 every U+0301 stress mark sits strictly on a Cyrillic vowel", () => {
  const raw = fs.readFileSync(DATA_PATH, "utf-8");
  for (let i = 0; i < raw.length; i++) {
    if (raw[i] === ACUTE) {
      assert.ok(
        i > 0 && CYR_VOWELS.has(raw[i - 1]),
        `Invalid U+0301 near: ${JSON.stringify(raw.slice(Math.max(0, i - 10), i + 10))}`
      );
    }
  }
});

test("Stage 45 contains no fabricated external URLs or personal email/phone PII", () => {
  const raw = fs.readFileSync(DATA_PATH, "utf-8");
  assert.equal(/https?:\/\//i.test(raw), false, "unexpected external URL found");
  assert.equal(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i.test(raw), false, "unexpected email found");
  assert.equal(/\+?\d{10,}/.test(raw), false, "unexpected long phone/ID digits found");
});

test("Stage 45 templates declare matching placeholders and riskRules compile & trigger properly", () => {
  const pack = loadPack();

  for (const tpl of pack.templates) {
    assert.ok(tpl.placeholders.length > 0, `empty placeholders in ${tpl.id}`);
    for (const ph of tpl.placeholders) {
      const token = `{{${ph}}}`;
      assert.ok(tpl.ru.includes(token), `${tpl.id}.ru missing ${token}`);
      assert.ok(tpl.zh.includes(token), `${tpl.id}.zh missing ${token}`);
    }
  }

  for (const rule of pack.riskRules) {
    const re = new RegExp(rule.pattern, "i");
    assert.ok(re.test(rule.sampleRu), `${rule.id} failed to match sampleRu: ${rule.sampleRu}`);
    assert.equal(re.test(""), false, `${rule.id} falsely matched empty string`);
    assert.ok(["high", "medium", "low"].includes(rule.severity), `${rule.id} invalid severity`);
  }
});

test("Stage 45 rendered trade quotes/contracts are blocked from public translation cache", () => {
  assert.equal(isSafeForPublicTranslationCache("合同编号 20260101，单价 12000 卢布"), false);
  assert.equal(isSafeForPublicTranslationCache("Договор №2026-01, предоплата 30%"), false);
  assert.equal(isSafeForPublicTranslationCache("Направляем проформа-инвойс на сумму 50000 юаней"), false);
  // Short generic trade term still safe
  assert.equal(isSafeForPublicTranslationCache("инвойс"), true);
});
