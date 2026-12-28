import test from "node:test";
import assert from "node:assert/strict";

import {
  suggestRussianFromWrongLayout,
  createTranslateInputController,
  buildDiagnosticInfo,
  mergeOverlappingStudyIntervals,
  evaluateNegotiationPriceMove,
  buildCampusChecklist,
} from "../src/ux_navigation_and_keyboard_engine.mjs";

import {
  GRAMMAR_REFERENCE_CARDS,
  checkPhaseVerbInfinitive,
  analyzeRussianSyllables,
  classifySubordinateRelation,
  checkFixedCasePatterns,
} from "../src/russian_grammar_deep_engine.mjs";

import {
  FROZEN_FREE_CAPABILITIES,
  buildLookupRequestPreview,
  validateControlledLexiconBatch,
  getQuotaHintMessage,
  authorizeAdminRedeemBatch,
  planNativeReviewSampling,
} from "../src/ops_audit_and_quota_engine.mjs";

test("B02/B03/B07/F08/G04/G05: wrong keyboard layout, undo clear, overlap merge & price direction", () => {
  assert.equal(suggestRussianFromWrongLayout("ghbdtn").suggestedRu, "привет");
  assert.equal(suggestRussianFromWrongLayout("привет"), null);

  const ctrl = createTranslateInputController({ maxScalars: 10, undoWindowMs: 5000 });
  assert.equal(ctrl.setText("12345678901").overLimit, true);
  ctrl.setText("Привет");
  ctrl.clear(1000);
  assert.equal(ctrl.getText(), "");
  assert.equal(ctrl.undoClear(3000).restored, true);
  assert.equal(ctrl.getText(), "Привет");

  const diag = buildDiagnosticInfo({ appVersion: "3.9.2", incidentId: "INC-1", speechRate: 5 });
  assert.equal(diag.speechRate, 2.0);
  assert.equal(diag.defaultSpeechRate, 1.0);

  const merged = mergeOverlappingStudyIntervals([
    { startMs: 0, endMs: 600_000 },       // 10 min
    { startMs: 300_000, endMs: 900_000 }, // overlaps 5 min -> total 15 min, NOT 20
  ]);
  assert.equal(merged.merged.length, 1);
  assert.equal(merged.totalMinutes, 15);

  const dropTo = evaluateNegotiationPriceMove({ currentPrice: 120, phrase: "降到95", moq: 500, orderQty: 600 });
  assert.equal(dropTo.newPrice, 95);
  assert.equal(dropTo.delta, -25);
  assert.equal(dropTo.meetsMoq, true);

  const dropBy = evaluateNegotiationPriceMove({ currentPrice: 120, phrase: "降低95", moq: 500, orderQty: 200 });
  assert.equal(dropBy.newPrice, 25);
  assert.equal(dropBy.delta, -95);
  assert.equal(dropBy.meetsMoq, false);

  const list = buildCampusChecklist([{ zh: "护照原件", ru: "Паспорт" }], { campus: "Главный корпус", building: "Б", room: "204" });
  assert.equal(list.location.room, "204");
  assert.equal(list.todos.length, 1);
});

test("C02-C08/D02/F05: grammar cards, phase verbs, syllable stress, clauses & fixed case error check", () => {
  assert.equal(GRAMMAR_REFERENCE_CARDS.comparativeLookup["выше"].base, "высо́кий");
  assert.equal(GRAMMAR_REFERENCE_CARDS.khotetConjugation.singular["я"], "хочу́");
  assert.equal(GRAMMAR_REFERENCE_CARDS.khotetConjugation.plural["мы"], "хоти́м");
  assert.equal(checkPhaseVerbInfinitive("начал", "impf").valid, true);
  assert.equal(checkPhaseVerbInfinitive("начал", "pf").valid, false);

  const moloko = analyzeRussianSyllables("молоко́");
  assert.equal(moloko.totalSyllables, 3);
  assert.equal(moloko.stressedSyllable, 3);

  assert.deepEqual(classifySubordinateRelation("Если будет дождь, мы останемся дома."), ["condition"]);
  assert.deepEqual(classifySubordinateRelation("Хотя было поздно, он работал."), ["concession"]);

  const errs = checkFixedCasePatterns("Я живу в Москва.");
  assert.equal(errs.length, 1);
  assert.equal(errs[0].suggestion, "в Москве");
});

test("D06/D08/I01/I02/I06: lookup preview, controlled intake, quota hints, admin scope & sampling", () => {
  assert.ok(FROZEN_FREE_CAPABILITIES.includes("offline_dictionary"));
  const prev = buildLookupRequestPreview({ query: "книга" });
  assert.equal(prev.includesPrivateContext, false);

  assert.equal(validateControlledLexiconBatch({ isAdmin: false, author: "a", sourceUrl: "https://x.com", acquiredDate: "2026-12-28", license: "CC-BY" }).allowed, false);
  assert.equal(validateControlledLexiconBatch({ isAdmin: true, author: "a", sourceUrl: "https://x.com", acquiredDate: "2026-12-28", license: "CC-BY" }).allowed, true);

  assert.equal(getQuotaHintMessage({ signedIn: false, remaining: 5 }).audience, "guest");
  assert.equal(getQuotaHintMessage({ signedIn: true, tier: "free", remaining: 5 }).audience, "free_signed_in");
  assert.notEqual(
    getQuotaHintMessage({ signedIn: false, remaining: 5 }).message,
    getQuotaHintMessage({ signedIn: true, tier: "free", remaining: 5 }).message
  );

  assert.equal(authorizeAdminRedeemBatch({ envName: "dev", actorScopes: [], expiryDays: 7 }).allowed, false);
  assert.equal(authorizeAdminRedeemBatch({ envName: "dev", actorScopes: ["redeem:batch:create"], expiryDays: 60 }).allowed, false);
  assert.equal(authorizeAdminRedeemBatch({ envName: "dev", actorScopes: ["redeem:batch:create"], expiryDays: 7, batchSize: 20 }).allowed, true);

  const plan = planNativeReviewSampling([
    { id: "1", highRisk: false },
    { id: "2", highRisk: true },
    { id: "3", highRisk: false },
    { id: "4", highRisk: true },
  ], { sampleRate: 0.25, minSample: 2 });
  assert.equal(plan.sampleCount, 2);
  assert.deepEqual(plan.sampledIds, ["2", "4"]);
});
