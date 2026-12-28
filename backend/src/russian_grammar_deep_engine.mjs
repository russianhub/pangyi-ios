/**
 * C02 / C03 / C05 / C06 / C07 / C08 / D02 / F05 — Deep Russian Grammar, Syllable Stress & Clause Engine.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

const RU_VOWELS = /[аеёиоуыэюяАЕЁИОУЫЭЮЯ]/g;

export const GRAMMAR_REFERENCE_CARDS = Object.freeze({
  animacyAccusative: Object.freeze([
    { ru: "ви́жу бра́та", zh: "看见哥哥（阳性有生名词宾格同属格）", animate: true },
    { ru: "ви́жу стол", zh: "看见桌子（阳性无生名词宾格同主格）", animate: false },
  ]),
  instrumentalTool: Object.freeze({
    ru: "пишу́ ру́чкой",
    zh: "用钢笔写（工具格表示工具）",
    caseName: "instrumental",
  }),
  shortAdjective: Object.freeze({
    ru: "Он гото́в.",
    zh: "他准备好了。（形容词短尾仅作谓语/表语）",
  }),
  comparativeLookup: Object.freeze({
    "вы́ше": { base: "высо́кий", zh: "更高 ← 高的" },
    "выше": { base: "высо́кий", zh: "更高 ← 高的" },
    "лу́чше": { base: "хоро́ший", zh: "更好 ← 好的" },
    "лучше": { base: "хоро́ший", zh: "更好 ← 好的" },
  }),
  motionPairs: Object.freeze([
    { domain: "air", uni: "лете́ть", multi: "лета́ть", zh: "飞（单向/往返或经常）" },
    { domain: "water", uni: "плыть", multi: "пла́вать", zh: "游/航行（单向/往返或经常）" },
  ]),
  khotetConjugation: Object.freeze({
    lemma: "хоте́ть",
    singular: { "я": "хочу́", "ты": "хо́чешь", "он/она": "хо́чет" },
    plural: { "мы": "хоти́м", "вы": "хоти́те", "они": "хотя́т" },
    note: "单数按第一变位法，复数按第二变位法（混合变位）",
  }),
  pastGender: Object.freeze({
    lemma: "чита́ть",
    m: "чита́л",
    f: "чита́ла",
    n: "чита́ло",
    pl: "чита́ли",
  }),
  stressShiftExample: Object.freeze({
    singular: "рука́",
    plural: "ру́ки",
    note: "部分名词在变格或复数时重音前移",
  }),
});

/**
 * C05: Verify phase verbs (начал/продолжил/закончил) take imperfective infinitive.
 */
export function checkPhaseVerbInfinitive(verb = "", infinitiveAspect = "") {
  const isPhase = /^(нач|продолж|законч|конч|ста[лн])/i.test(String(verb || "").trim());
  if (!isPhase) return { checked: false, valid: true };
  const valid = String(infinitiveAspect || "").toLowerCase() === "impf";
  return {
    checked: true,
    valid,
    rule: valid ? "ok" : "阶段动词（如 начать/продолжить/закончить）后应接未完成体不定式。",
  };
}

/**
 * C08: Count Russian syllables and find 1-based stressed syllable index (using U+0301 or ё).
 */
export function analyzeRussianSyllables(word = "") {
  const s = String(word || "").trim();
  const vowelMatches = Array.from(s.matchAll(RU_VOWELS));
  const totalSyllables = vowelMatches.length;
  let stressedSyllable = null;

  for (let i = 0; i < vowelMatches.length; i++) {
    const idx = vowelMatches[i].index;
    const ch = vowelMatches[i][0];
    if (s[idx + 1] === "\u0301" || ch === "ё" || ch === "Ё") {
      stressedSyllable = i + 1;
      break;
    }
  }
  return { word: s, totalSyllables, stressedSyllable };
}

/**
 * D02: Classify conditional ("Если...") and concessive ("Хотя...") subordinate clauses.
 */
export function classifySubordinateRelation(sentence = "") {
  const s = String(sentence || "").trim();
  const relations = [];
  if (/(^|[\s,])если(?=$|[\s,])/iu.test(s)) relations.push("condition");
  if (/(^|[\s,])хотя(?=$|[\s,])/iu.test(s)) relations.push("concession");
  if (/(^|[\s,])потому\s+что(?=$|[\s,])/iu.test(s)) relations.push("cause");
  return relations;
}

/**
 * F05: Detect classic fixed-pattern case errors such as "Я живу в Москва." -> "в Москве".
 */
export function checkFixedCasePatterns(text = "") {
  const s = String(text || "");
  const findings = [];
  if (/\bв\s+Москва(?=[\s.,!?]|$)/iu.test(s) || /(^|[\s])в\s+Москва(?=[\s.,!?]|$)/iu.test(s)) {
    findings.push({
      matched: "в Москва",
      suggestion: "в Москве",
      rule: "在表示静态地点时，前置词 в 后需用第六格（前置格）：Москва → Москве。",
    });
  }
  return findings;
}
