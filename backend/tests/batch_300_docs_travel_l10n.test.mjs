import test from "node:test";
import assert from "node:assert/strict";

import {
  validateLocalDocumentHeader,
  cleanLocalOcrText,
  sanitizeSubtitleTimeline,
  importDomainGlossaryUtf8,
} from "../src/document_and_ocr_guard.mjs";

import {
  TRAVEL_OFFLINE_SCENARIOS,
  composeStructuredTradeEmail,
  extractContractHeaderPinned,
} from "../src/travel_and_email_engine.mjs";

import {
  BILINGUAL_UI_GLOSSARY,
  formatRussianCount,
  buildDictationExercise,
  evaluateTranslationCandidate,
} from "../src/dictation_and_l10n_engine.mjs";

test("H01/H02/H03/H07: doc magic bytes, OCR cleanup, subtitle overlap & glossary import", () => {
  assert.equal(validateLocalDocumentHeader({ fileName: "a.pdf", headerBytes: [0x25, 0x50, 0x44, 0x46, 0x2d], sizeBytes: 100, userConsented: false }).ok, false);
  assert.equal(validateLocalDocumentHeader({ fileName: "fake.pdf", headerBytes: [0x00, 0x01, 0x02], sizeBytes: 100, userConsented: true }).ok, false);
  assert.equal(validateLocalDocumentHeader({ fileName: "real.pdf", headerBytes: [0x25, 0x50, 0x44, 0x46, 0x2d], sizeBytes: 100, userConsented: true }).ok, true);
  assert.equal(validateLocalDocumentHeader({ fileName: "real.docx", headerBytes: [0x50, 0x4b, 0x03, 0x04], sizeBytes: 100, userConsented: true }).ok, true);

  const ocr = cleanLocalOcrText("при-\nвет   test@example.com  +7 999 123 4567", { redactPii: true });
  assert.ok(ocr.startsWith("привет"));
  assert.ok(ocr.includes("[redacted-email]"));
  assert.ok(ocr.includes("[redacted-phone]"));

  assert.equal(sanitizeSubtitleTimeline([], { userConsented: false }).ok, false);
  const sub = sanitizeSubtitleTimeline([
    { startMs: 0, endMs: 2000, text: "Привет" },
    { startMs: 1500, endMs: 3000, text: "Мир" },
  ], { userConsented: true });
  assert.equal(sub.ok, true);
  assert.equal(sub.overlapFixed, 1);
  assert.equal(sub.cues[1].startMs, 2000);

  const gloss = importDomainGlossaryUtf8("\uFEFF术语,首选译法,禁用译法,例句\nсрок поставки,交期,交付期|交货日,Срок поставки 20 дней.\nконфликт,冲突,冲突,bad\n");
  assert.equal(gloss.ok, true);
  assert.equal(gloss.terms.length, 1);
  assert.equal(gloss.conflicts.length, 1);
});

test("G01/G03/G08: travel signs, structured trade email & pinned contract header", () => {
  assert.equal(TRAVEL_OFFLINE_SCENARIOS.length, 4);
  const airportSigns = TRAVEL_OFFLINE_SCENARIOS[0].signs.map((s) => s.ru);
  assert.ok(airportSigns.includes("ВХОД"));
  assert.ok(airportSigns.includes("ВЫ́ХОД"));

  const mail = composeStructuredTradeEmail({
    subject: "Поставка заказа №12",
    body: "Уточняем срок поставки по условиям FOB.",
    deliveryTerm: "FOB",
  });
  assert.equal(mail.ok, true);
  assert.equal(mail.hasLeadTimeTerm, true);
  assert.deepEqual(mail.warnings, []);

  assert.equal(extractContractHeaderPinned("Договор № PY-2026/01 от 28.12.2026", { userConsented: false }).ok, false);
  const hdr = extractContractHeaderPinned("Договор № PY-2026/01 от 28.12.2026", { userConsented: true });
  assert.equal(hdr.ok, true);
  assert.equal(hdr.contractNumber, "PY-2026/01");
  assert.equal(hdr.signedDate, "28.12.2026");
});

test("F01/B06/D07: dictation cloze/full modes, Russian 1/2/5/11/21 plurals & double-negation guard", () => {
  assert.equal(BILINGUAL_UI_GLOSSARY.translate.ru, "Перевод");
  assert.equal(formatRussianCount(1, ["слово", "слова", "слов"]), "1 слово");
  assert.equal(formatRussianCount(2, ["слово", "слова", "слов"]), "2 слова");
  assert.equal(formatRussianCount(5, ["слово", "слова", "слов"]), "5 слов");
  assert.equal(formatRussianCount(11, ["слово", "слова", "слов"]), "11 слов");
  assert.equal(formatRussianCount(21, ["слово", "слова", "слов"]), "21 слово");

  const cloze = buildDictationExercise("Я живу в Москве.", { mode: "cloze", blankWord: "Москве" });
  assert.equal(cloze.ok, true);
  assert.equal(cloze.prompt, "Я живу в ____.");

  const badNeg = evaluateTranslationCandidate({
    sourceRu: "Я не могу не согласиться.",
    candidateZh: "我不同意。",
    acceptedReferences: ["我不能不同意。", "我完全同意。"],
  });
  assert.equal(badNeg.passed, false);
  assert.equal(badNeg.reason, "double_negation_inverted");

  const goodNeg = evaluateTranslationCandidate({
    sourceRu: "Я не могу не согласиться.",
    candidateZh: "我不能不同意。",
    acceptedReferences: ["我不能不同意。", "我完全同意。"],
  });
  assert.equal(goodNeg.passed, true);
});
