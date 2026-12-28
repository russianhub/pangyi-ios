import test from "node:test";
import assert from "node:assert/strict";

import {
  classifyConsonantHardness,
  attachReflexiveSuffix,
  agreePossessiveMoy,
  MOTION_PREFIX_MEANINGS,
  selectKotoryiNominative,
  groupDictionarySenses,
} from "../src/russian_morphology_and_lexicon_engine.mjs";

test("C01/C03/C06/C07: phonetics hardness, reflexive -ся/-сь, possessive мой & motion prefixes", () => {
  assert.equal(classifyConsonantHardness("ж"), "always_hard");
  assert.equal(classifyConsonantHardness("ч"), "always_soft");
  assert.equal(classifyConsonantHardness("н"), "paired_hard_soft");

  assert.equal(attachReflexiveSuffix("учу́"), "учу́сь");
  assert.equal(attachReflexiveSuffix("учи́ть"), "учи́ться");
  assert.equal(attachReflexiveSuffix("у́чится".slice(0, -2)), "у́чится");

  assert.equal(agreePossessiveMoy("m"), "мой");
  assert.equal(agreePossessiveMoy("f"), "моя́");
  assert.equal(agreePossessiveMoy("n"), "моё");
  assert.equal(agreePossessiveMoy("pl"), "мои́");

  assert.equal(Object.keys(MOTION_PREFIX_MEANINGS).length, 5);
  assert.equal(MOTION_PREFIX_MEANINGS["при-"].direction, "arrival");
});

test("D02/D06/D08: который agreement & polysemous dictionary sense grouping without loss", () => {
  assert.equal(selectKotoryiNominative("m"), "кото́рый");
  assert.equal(selectKotoryiNominative("f"), "кото́рая");
  assert.equal(selectKotoryiNominative("n"), "кото́рое");
  assert.equal(selectKotoryiNominative("pl"), "кото́рые");

  const grouped = groupDictionarySenses([
    { pos: "noun", stressed: "за́мок", glossZh: "城堡" },
    { pos: "noun", stressed: "замо́к", glossZh: "锁" },
    { pos: "noun", stressed: "замо́к", glossZh: "锁" }, // exact duplicate
    { pos: "verb", stressed: "пла́чу", glossZh: "哭" },
  ]);
  assert.equal(grouped.noun.length, 2);
  assert.equal(grouped.verb.length, 1);
});
