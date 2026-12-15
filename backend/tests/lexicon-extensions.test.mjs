import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const dataPath = path.resolve(__dirname, "../data/lexicon-extensions.json");

test("lexicon-extensions.json has root families, замок homograph senses, and U+0301 accents", () => {
  const data = JSON.parse(fs.readFileSync(dataPath, "utf8"));
  assert.equal(data.version, 1);
  assert.equal(data.language, "ru");
  assert.ok(data.rootFamilies.length >= 4);
  const zamok = data.homographs.find((h) => h.baseWord === "замок");
  assert.ok(zamok && zamok.senses.length === 2);
  assert.notEqual(zamok.senses[0].id, zamok.senses[1].id);
  assert.ok(zamok.senses[0].stressed.includes("\u0301"));
  assert.ok(zamok.senses[1].stressed.includes("\u0301"));
});
