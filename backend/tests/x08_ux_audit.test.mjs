import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";

function parseStrings(path) {
  const txt = readFileSync(path, "utf8");
  const out = new Map();
  const re = /^"([^"]+)"\s*=\s*"((?:\\.|[^"\\])*)";/gm;
  let m;
  while ((m = re.exec(txt)) !== null) {
    out.set(m[1], m[2]);
  }
  return out;
}

function walkSwift(dir, out = []) {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    const st = statSync(p);
    if (st.isDirectory()) walkSwift(p, out);
    else if (name.endsWith(".swift")) out.push(p);
  }
  return out;
}

test("X08 audit: zh-Hans and ru Localizable.strings have exact key parity and non-empty values", () => {
  const zh = parseStrings("App/zh-Hans.lproj/Localizable.strings");
  const ru = parseStrings("App/ru.lproj/Localizable.strings");
  assert.ok(zh.size >= 80, "Expected at least 80 localization keys");
  assert.deepEqual([...zh.keys()].sort(), [...ru.keys()].sort());
  for (const [k, v] of zh) assert.ok(v.trim().length > 0, `Empty zh value for ${k}`);
  for (const [k, v] of ru) assert.ok(v.trim().length > 0, `Empty ru value for ${k}`);
});

test("X08/G04/G05 audit: zero .hashValue and zero insecure http:// URLs in App/ and Sources/", () => {
  const files = [...walkSwift("App"), ...walkSwift("Sources")];
  for (const file of files) {
    const src = readFileSync(file, "utf8").replace(/^\s*\/\/.*$/gm, "");
    assert.ok(!src.includes(".hashValue"), `Forbidden .hashValue in ${file}`);
    assert.ok(!/http:\/\/[^\s"']+/.test(src), `Forbidden insecure http:// URL in ${file}`);
  }
});

test("G07/G08/OPT-002 audit: PrivacyInfo.xcprivacy intact and OfflineData bundled in Release", () => {
  const privacy = readFileSync("App/PrivacyInfo.xcprivacy", "utf8");
  assert.ok(privacy.includes("<key>NSPrivacyTracking</key>"));
  assert.ok(privacy.includes("<false/>"));
  assert.ok(privacy.includes("CA92.1"));

  const pbx = readFileSync("Pangyi.xcodeproj/project.pbxproj", "utf8");
  assert.ok(!pbx.includes('EXCLUDED_SOURCE_FILE_NAMES = "OfflineData/*.json"'), "OfflineData must not be excluded in Release");

  const required = [
    "alphabet.json", "assist.json", "exams.json", "grammar.json", "lexicon.json",
    "listening.json", "morphology.json", "reading-articles.json", "resources.json",
    "speaking.json", "wordbooks.json"
  ];
  for (const name of required) {
    const raw = readFileSync(join("App/OfflineData", name), "utf8");
    const parsed = JSON.parse(raw);
    assert.ok(parsed && typeof parsed === "object", `${name} must be valid JSON object`);
  }
});
