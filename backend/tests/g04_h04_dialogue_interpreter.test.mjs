import test from "node:test";
import assert from "node:assert/strict";

import {
  BUSINESS_NEGOTIATION_PHRASES,
  createInterpreterSession,
} from "../src/dialogue_interpreter_engine.mjs";

test("G04: business negotiation phrases cover 5 core topics with valid U+0301 stress", () => {
  assert.equal(BUSINESS_NEGOTIATION_PHRASES.length, 5);
  const topics = new Set(BUSINESS_NEGOTIATION_PHRASES.map((p) => p.topic));
  assert.deepEqual([...topics].sort(), ["incoterms", "lead_time", "payment", "price", "quality"]);
  const badStress = /(?<![АЕЁИОУЫЭЮЯаеёиоуыэюя])\u0301/;
  for (const p of BUSINESS_NEGOTIATION_PHRASES) {
    assert.ok(p.zh && p.ru);
    assert.equal(badStress.test(p.ru), false, `bad stress in ${p.id}: ${p.ru}`);
  }
});

test("H04: local interpreter session alternates speakers, masks PII on export, supports undo & clear", () => {
  const s = createInterpreterSession({ initialSpeaker: "zh" });
  assert.equal(s.getActiveSpeaker(), "zh");
  assert.equal(s.addTurn({ sourceText: "   " }).ok, false);

  s.addTurn({ sourceText: "请联系 sales@example.com", translatedText: "Свяжитесь по sales@example.com" });
  assert.equal(s.getActiveSpeaker(), "ru");
  s.addTurn({ sourceText: "Позвоните +7 999 123 4567", translatedText: "请拨打 +7 999 123 4567" });
  assert.equal(s.getTurns().length, 2);

  const exported = s.exportText({ maskPii: true });
  assert.ok(!exported.includes("sales@example.com"));
  assert.ok(!exported.includes("999 123 4567"));
  assert.ok(exported.includes("[redacted-email]"));
  assert.ok(exported.includes("[redacted-phone]"));

  const undone = s.undoLast();
  assert.equal(undone.speaker, "ru");
  assert.equal(s.getTurns().length, 1);

  s.clearAll();
  assert.equal(s.getTurns().length, 0);
  assert.equal(s.getActiveSpeaker(), "zh");
});
