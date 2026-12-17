import test from "node:test";
import assert from "node:assert/strict";
import {
  isValidStressedRussian,
  parseUniMorphTSV,
  parseWiktextractJSONL,
  buildPackAndManifest,
} from "../scripts/build_open_lexicon_pack.mjs";

test("open lexicon builder: validates Cyrillic stress marks properly", () => {
  assert.equal(isValidStressedRussian("приве\u0301т"), true);
  assert.equal(isValidStressedRussian("за\u0301мок"), true);
  assert.equal(isValidStressedRussian("п\u0301ривет"), false); // acute on consonant
  assert.equal(isValidStressedRussian("hello"), false);
});

test("open lexicon builder: parses UniMorph TSV and Wiktextract JSONL into SHA256-verified pack & manifest", () => {
  const unimorph = [
    "# comment",
    "студент\tстудента\tN;ANIM;MASC;SG;GEN",
    "студент\tстуденты\tN;ANIM;MASC;PL;NOM",
    "книга\tкниги\tN;INAN;FEM;PL;NOM",
  ].join("\n");

  const wiktextract = [
    JSON.stringify({
      lang_code: "en",
      word: "hello",
      pos: "intj",
      senses: [{ glosses: ["greeting"] }],
    }),
    JSON.stringify({
      lang_code: "ru",
      word: "студент",
      pos: "noun",
      forms: [{ form: "студе\u0301нт", tags: ["canonical"] }],
      senses: [
        {
          glosses: ["大学生；学生"],
          examples: [{ text: "Он студент.", translation: "他是大学生。" }],
        },
      ],
    }),
    JSON.stringify({
      lang_code: "ru",
      word: "замок",
      pos: "noun",
      forms: [{ form: "за\u0301мок", tags: ["canonical"] }],
      senses: [{ glosses: ["城堡"] }],
    }),
    JSON.stringify({
      lang_code: "ru",
      word: "замок",
      pos: "noun",
      forms: [{ form: "замо\u0301к", tags: ["canonical"] }],
      senses: [{ glosses: ["锁"] }],
    }),
  ].join("\n");

  const morphMap = parseUniMorphTSV(unimorph);
  assert.equal(morphMap.get("студент").length, 2);

  const { entries, stats } = parseWiktextractJSONL(wiktextract, morphMap);
  assert.equal(stats.skippedNonRussian, 1);
  assert.equal(stats.accepted, 3); // студент + за́мок + замо́к (homographs preserved!)
  assert.equal(stats.withStress, 3);
  assert.equal(stats.withForms, 1);
  assert.equal(stats.withExamples, 1);

  const student = entries.find((e) => e.lemma === "студент");
  assert.equal(student.stress, "студе\u0301нт");
  assert.equal(student.forms.length, 2);

  const built = buildPackAndManifest({
    packId: "ru-wiktionary-core",
    titleZh: "维基词典 + UniMorph 俄语扩展词库",
    titleRu: "Расширенный словарь",
    version: 1,
    license: "CC BY-SA 4.0 / CC BY-SA 3.0",
    licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
    attribution: "Wiktionary (CC BY-SA 4.0) & UniMorph (CC BY-SA 3.0)",
    downloadURL: "https://github.com/russianhub/pangyi-ios/releases/download/lexicon-v1/ru-wiktionary-core-v1.json",
    entries,
    updatedAt: "2026-12-17",
  });

  assert.equal(built.manifest.schemaVersion, 1);
  assert.equal(built.manifest.packs.length, 1);
  assert.match(built.sha256, /^[0-9a-f]{64}$/);
  assert.equal(built.manifest.packs[0].byteSize, built.byteSize);
  assert.equal(built.manifest.packs[0].entryCount, 3);
});

test("open lexicon builder: prioritizes core words and caps maxEntries for zhwiktionary bundled core pack", async () => {
  const { parsePriorityWords, buildPackPayload } = await import("../scripts/build_open_lexicon_pack.mjs");
  const priority = parsePriorityWords("# exam core\nкни́га\n");
  const jsonl = [
    JSON.stringify({ lang: "俄语", word: "редкий", pos: "noun", senses: [{ glosses: ["罕见词"] }] }),
    JSON.stringify({ lang: "俄語", word: "дом", pos: "noun", forms: [{ form: "дом", tags: ["canonical"] }], senses: [{ glosses: ["房子"] }] }),
    JSON.stringify({ lang: "俄语", word: "книга", pos: "noun", forms: [{ form: "кни\u0301га", tags: ["canonical"] }], senses: [{ glosses: ["书；书籍"] }] }),
    JSON.stringify({ lang: "英语", word: "book", pos: "noun", senses: [{ glosses: ["书"] }] }),
  ].join("\n");

  const { entries, stats } = parseWiktextractJSONL(jsonl, new Map(), {
    maxEntries: 2,
    priorityWords: priority,
  });

  assert.equal(stats.skippedNonRussian, 1);
  assert.equal(stats.accepted, 2);
  assert.equal(stats.truncated, 1);
  assert.equal(stats.priorityMatched, 1);
  assert.ok(entries.some((e) => e.lemma === "книга"));
  assert.ok(entries.some((e) => e.lemma === "дом"));
  assert.ok(!entries.some((e) => e.lemma === "редкий"));

  const core = buildPackPayload({
    packId: "ru-core-bundled",
    version: 1,
    license: "CC BY-SA 4.0",
    licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
    attribution: "Chinese Wiktionary via Wiktextract / kaikki.org (CC BY-SA 4.0)",
    entries,
  });
  assert.equal(core.packPayload.entryCount, 2);
  assert.match(core.sha256, /^[0-9a-f]{64}$/);
});
