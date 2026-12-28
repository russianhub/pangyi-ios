/**
 * B04 / D03 / D04 — UTF-16 Range Russian Tokenizer, Word-Family Derivation & Core Collocations.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

// Matches Russian words including internal hyphen (e.g. по-русски, кто-то) and combining acute U+0301,
// while separating em/en dashes (— / –) and surrounding punctuation.
const RU_WORD_RE = /[\u0400-\u04ff\u0301]+(?:-[\u0400-\u04ff\u0301]+)*/gu;

/**
 * B04-02 / B04-03 / B04-04: Tokenize Russian text into exact UTF-16 [start, end) ranges.
 * Preserves decomposing U+0301 accents, ё, internal hyphens, and exact coordinates around emoji/dashes.
 */
export function tokenizeRussianUtf16Ranges(text) {
  const s = String(text || "");
  const tokens = [];
  let m;
  RU_WORD_RE.lastIndex = 0;
  while ((m = RU_WORD_RE.exec(s)) !== null) {
    const raw = m[0];
    // Skip lone combining marks if malformed
    if (!/[\u0400-\u04ff]/.test(raw)) continue;
    tokens.push({
      text: raw,
      normalized: raw.replace(/\u0301/g, "").toLowerCase(),
      utf16Start: m.index,
      utf16End: m.index + raw.length,
    });
  }
  return tokens;
}

/**
 * B04-02: Locate the exact token at a tapped UTF-16 offset (disambiguating repeated words in a sentence).
 */
export function findTokenAtUtf16Offset(text, offset) {
  const pos = Number(offset);
  if (!Number.isInteger(pos) || pos < 0) return null;
  const tokens = tokenizeRussianUtf16Ranges(text);
  return tokens.find((t) => pos >= t.utf16Start && pos < t.utf16End) || null;
}

/**
 * D03-02..05: Core Russian word-family & stem-alternation reference (`писать` family).
 */
export const PISAT_WORD_FAMILY = Object.freeze({
  root: "пис-/пиш-",
  baseLemma: "писа́ть",
  members: Object.freeze([
    Object.freeze({ form: "пишу́", lemma: "писа́ть", relation: "stem_alternation", note: "词干辅音交替 с→ш（第一人称单数现在时）" }),
    Object.freeze({ form: "подписа́ть", lemma: "подписа́ть", prefix: "под-", relation: "prefixed_verb", note: "前缀 под- 带来「签署、签字」义" }),
    Object.freeze({ form: "переписа́ть", lemma: "переписа́ть", prefix: "пере-", relation: "prefixed_verb", note: "前缀 пере- 可表示「重写」或「抄写」", examples: ["переписа́ть текст за́ново（重写文本）", "переписа́ть ле́кцию у дру́га（抄朋友的笔记）"] }),
    Object.freeze({ form: "записа́ть", lemma: "записа́ть", prefix: "за-", relation: "verb_noun_pair", pairedNoun: "за́пись", note: "动词 записа́ть（记录）对应名词 за́пись（记录/预约）" }),
  ]),
});

/**
 * D04-02..05: Core Russian collocations with required preposition & case governance.
 */
export const CORE_COLLOCATIONS = Object.freeze([
  Object.freeze({ id: "col-01", ru: "задава́ть вопро́с", zh: "提问", governedCase: "宾格（第四格）", exampleRu: "Студе́нт задаёт вопро́с преподава́телю." }),
  Object.freeze({ id: "col-02", ru: "си́льный дождь", zh: "大雨", governedCase: "形容词+名词搭配", exampleRu: "Сего́дня на у́лице идёт си́льный дождь." }),
  Object.freeze({ id: "col-03", ru: "обраща́ть внима́ние на", zh: "注意……", preposition: "на", governedCase: "宾格（第四格）", exampleRu: "Обрати́те внима́ние на э́то пра́вило." }),
  Object.freeze({ id: "col-04", ru: "зави́сеть от", zh: "取决于……", preposition: "от", governedCase: "属格（第二格）", exampleRu: "Резульа́т зави́сит от ва́шего реше́ния.".replace("Резульа́т", "Результа́т") }),
]);
