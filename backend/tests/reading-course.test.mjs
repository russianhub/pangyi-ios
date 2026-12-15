import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const dataPath = path.resolve(__dirname, "../data/reading-articles.json");

function loadReadingData() {
  return JSON.parse(fs.readFileSync(dataPath, "utf8"));
}

test("reading-articles.json has A1/A2/B1 x 3 original articles with 3 valid questions each", () => {
  const data = loadReadingData();
  assert.equal(data.version, 1);
  assert.equal(data.language, "ru");
  assert.equal(data.articles.length, 9);

  const byLevel = { A1: 0, A2: 0, B1: 0 };
  const ids = new Set();

  for (const article of data.articles) {
    assert.ok(!ids.has(article.id), `duplicate id ${article.id}`);
    ids.add(article.id);
    assert.ok(article.version >= 1);
    assert.ok(article.level in byLevel, `unexpected level ${article.level}`);
    byLevel[article.level] += 1;
    assert.ok(article.paragraphs.length >= 2);
    assert.ok(article.keywords.length >= 4);
    assert.equal(article.questions.length, 3, `${article.id} must have 3 comprehension questions`);

    for (const para of article.paragraphs) {
      assert.ok(para.sentences.length >= 2);
      for (const s of para.sentences) {
        assert.ok(s.ruText.length > 0 && s.zhText.length > 0);
        assert.ok(
          s.stressedRu.includes("\u0301") || s.stressedRu.includes("ё"),
          `sentence ${s.id} should include stress mark or ё`
        );
      }
    }

    for (const q of article.questions) {
      assert.equal(q.optionsZh.length, 4);
      assert.equal(q.optionsRu.length, 4);
      assert.ok(q.correctIndex >= 0 && q.correctIndex < 4);
      assert.equal(new Set(q.optionsZh).size, 4, `unique zh options for ${q.id}`);
      assert.equal(new Set(q.optionsRu).size, 4, `unique ru options for ${q.id}`);
    }
  }

  assert.deepEqual(byLevel, { A1: 3, A2: 3, B1: 3 });
});

test("sampleArticle covers accents, hyphens, emoji, mixed text, and repeated words", () => {
  const { sampleArticle } = loadReadingData();
  assert.equal(sampleArticle.id, "sample-clinic");
  const allStressed = sampleArticle.paragraphs.flatMap((p) => p.sentences.map((s) => s.stressedRu)).join(" ");
  assert.ok(allStressed.includes("\u0301"), "must include acute accent");
  assert.ok(allStressed.includes("по-ру\u0301сски") || allStressed.includes("по-бы\u0301строму"), "must include hyphenated word");
  assert.ok(allStressed.includes("🏥") && allStressed.includes("☕️"), "must include emoji");
  assert.ok(allStressed.includes("15:00") && allStressed.includes("下午三点"), "must include mixed text");

  const repeatedSentence = sampleArticle.paragraphs[0].sentences[1].ruText;
  const matches = repeatedSentence.match(/врач/g) || [];
  assert.ok(matches.length >= 2, "must include repeated word in the same sentence");
});

test("newsItems are honestly marked as sample exercises with zero fabricated URLs", () => {
  const { newsItems } = loadReadingData();
  assert.ok(newsItems.length >= 3);
  for (const item of newsItems) {
    assert.equal(item.isSampleExercise, true);
    assert.equal(item.sourceURL, null);
    assert.match(item.publishedDate, /^\d{4}-\d{2}-\d{2}$/);
    assert.ok(item.sourceNameZh.includes("示例"));
    assert.ok(item.sentences.length >= 2);
  }
});
