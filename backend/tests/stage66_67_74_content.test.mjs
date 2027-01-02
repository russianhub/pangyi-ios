import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";

const CYRILLIC_VOWELS = new Set([..."аеёиоуыэюяАЕЁИОУЫЭЮЯ"]);

function assertStressValid(raw, label) {
  for (let i = 0; i < raw.length; i++) {
    if (raw[i] === "\u0301") {
      const prev = raw[i - 1];
      assert.ok(CYRILLIC_VOWELS.has(prev), `Invalid U+0301 after '${prev}' in ${label}`);
    }
  }
}

function sha256File(filePath) {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

test("Stage 66/67 graded-reading-pack.json has 6 bilingual articles, 12 questions & valid U+0301", () => {
  const fp = path.resolve(process.cwd(), "backend/data/graded-reading-pack.json");
  const raw = fs.readFileSync(fp, "utf8");
  assertStressValid(raw, "graded-reading-pack.json");
  const data = JSON.parse(raw);
  assert.equal(data.license, "pangyi-original-v1");
  assert.equal(data.articles.length, 6);
  const totalQuestions = data.articles.reduce((s, a) => s + a.questions.length, 0);
  assert.equal(totalQuestions, 12);
  for (const a of data.articles) {
    assert.ok(a.paragraphs.length >= 2);
    for (const q of a.questions) {
      assert.ok(q.answerIndex >= 0 && q.answerIndex < q.options.length);
    }
  }
});

test("Stage 74 trki-practice-pack.json has 12 original non-official questions & valid U+0301", () => {
  const fp = path.resolve(process.cwd(), "backend/data/trki-practice-pack.json");
  const raw = fs.readFileSync(fp, "utf8");
  assertStressValid(raw, "trki-practice-pack.json");
  const data = JSON.parse(raw);
  assert.equal(data.license, "pangyi-original-v1");
  assert.ok(data.noticeZh.includes("非 ТРКИ 官方真题"));
  assert.equal(data.items.length, 12);
  const ids = new Set();
  for (const item of data.items) {
    assert.ok(!ids.has(item.id));
    ids.add(item.id);
    assert.ok(item.answerIndex >= 0 && item.answerIndex < item.options.length);
  }
});

test("Offline asset SHA-256 parity between backend/data and Android assets/offline_data", () => {
  const androidRoot = process.env.PANGYI_ANDROID_DIR
    ? path.resolve(process.env.PANGYI_ANDROID_DIR)
    : path.resolve("../pangyi-android-stage45");
  const androidDir = path.join(androidRoot, "app/src/main/assets/offline_data");
  if (!fs.existsSync(androidDir)) {
    if (process.env.CI === "true") {
      assert.fail(`PANGYI_ANDROID_DIR offline_data missing in CI: ${androidDir}`);
    }
    return;
  }
  const syncedFiles = [
    "trade-workbench.json",
    "placement-diagnostic.json",
    "speaking-scenarios.json",
    "study-abroad-guide.json",
    "campus-life-dictionary.json",
    "pro-terminology.json",
    "graded-reading-pack.json",
    "trki-practice-pack.json",
  ];
  for (const name of syncedFiles) {
    const src = path.resolve(process.cwd(), "backend/data", name);
    const dst = path.join(androidDir, name);
    assert.ok(fs.existsSync(dst), `Missing synced Android asset: ${name}`);
    assert.equal(sha256File(src), sha256File(dst), `SHA-256 mismatch for ${name}`);
  }
});
