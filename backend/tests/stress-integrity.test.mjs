import test from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const dataDir = join(fileURLToPath(new URL(".", import.meta.url)), "../data");
const CYRILLIC_VOWELS = new Set("аеиоуыэюяАЕИОУЫЭЮЯёЁ".split(""));

test("Every U+0301 stress mark across all backend/data/*.json sits on a Cyrillic vowel", () => {
  const files = readdirSync(dataDir).filter((f) => f.endsWith(".json")).sort();
  assert.ok(files.length >= 11);
  const bad = [];
  for (const file of files) {
    const text = readFileSync(join(dataDir, file), "utf8");
    for (let i = 0; i < text.length; i++) {
      if (text[i] === "\u0301") {
        const prev = i > 0 ? text[i - 1] : "";
        if (!CYRILLIC_VOWELS.has(prev)) {
          bad.push(`${file}: ${text.slice(Math.max(0, i - 10), i + 10)}`);
        }
      }
    }
  }
  assert.deepEqual(bad, [], `Found misplaced U+0301 stress marks: ${bad.join("; ")}`);
});

test("Enriched resources, lexicon, and assist packs meet expanded content floors", () => {
  const resources = JSON.parse(readFileSync(join(dataDir, "resources-samples.json"), "utf8"));
  assert.ok(resources.libraryTexts.length >= 6);
  assert.ok(resources.videoDialogues.length >= 4);
  assert.ok(resources.filmWords.length >= 16);
  assert.ok(resources.podcastEpisodes.length >= 4);

  const lexicon = JSON.parse(readFileSync(join(dataDir, "lexicon-extensions.json"), "utf8"));
  assert.ok(lexicon.rootFamilies.length >= 12);
  assert.ok(lexicon.homographs.length >= 10);
  assert.ok(Object.keys(lexicon.accentDictionary).length >= 50);

  const assist = JSON.parse(readFileSync(join(dataDir, "assist-course.json"), "utf8"));
  assert.ok(assist.slavicPhrases.length >= 14);
  assert.ok(assist.tutorQA.length >= 14);
  assert.ok(assist.dialoguePrompts.length >= 8);

  const exams = JSON.parse(readFileSync(join(dataDir, "exams-course.json"), "utf8"));
  assert.ok(exams.questions.length >= 36);

  const speaking = JSON.parse(readFileSync(join(dataDir, "speaking-course.json"), "utf8"));
  assert.ok(speaking.scenarios.length >= 6);
});
