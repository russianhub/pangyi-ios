/**
 * F01 / B06 / D07 — Dictation Cloze Builder, Russian Pluralization/UI Glossary & Double-Negation Eval Guard.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

export const BILINGUAL_UI_GLOSSARY = Object.freeze({
  translate: Object.freeze({ zh: "翻译", ru: "Перевод" }),
  dictionary: Object.freeze({ zh: "词典", ru: "Словарь" }),
  review: Object.freeze({ zh: "复习", ru: "Повторение" }),
  profile: Object.freeze({ zh: "我的", ru: "Профиль" }),
});

/**
 * B06: Russian cardinal pluralization rule covering 1, 2-4, 5-20, 11-14, 21...
 */
export function formatRussianCount(n, [one, few, many]) {
  const abs = Math.abs(Math.trunc(Number(n) || 0));
  const mod100 = abs % 100;
  const mod10 = abs % 10;
  let form = many;
  if (mod100 < 11 || mod100 > 14) {
    if (mod10 === 1) form = one;
    else if (mod10 >= 2 && mod10 <= 4) form = few;
  }
  return `${abs} ${form}`;
}

/**
 * F01-01/02: Build either full-sentence dictation or targeted blank-word cloze from verified listening sentence.
 */
export function buildDictationExercise(sentence = "", { mode = "full", blankWord = "" } = {}) {
  const clean = String(sentence || "").trim();
  if (!clean) return { ok: false, error: "empty_sentence" };
  if (mode === "cloze") {
    const target = String(blankWord || "").trim();
    if (!target || !clean.toLowerCase().includes(target.toLowerCase())) {
      return { ok: false, error: "blank_word_not_found" };
    }
    const re = new RegExp(target.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "i");
    return {
      ok: true,
      mode: "cloze",
      prompt: clean.replace(re, "____"),
      expectedAnswer: target,
    };
  }
  return {
    ok: true,
    mode: "full",
    prompt: "",
    expectedAnswer: clean,
  };
}

/**
 * D07-01/02: Multi-reference translation evaluator + double-negation semantic guard
 * (e.g. "Я не могу не согласиться" => affirmative "我不能不同意 / 我完全同意", NOT negative "我不同意").
 */
export function evaluateTranslationCandidate({
  sourceRu = "",
  candidateZh = "",
  acceptedReferences = [],
} = {}) {
  const cand = String(candidateZh || "").trim();
  const refs = (acceptedReferences || []).map((r) => String(r || "").trim()).filter(Boolean);
  if (!cand) return { passed: false, reason: "empty_candidate" };

  const hasDoubleNegationRu = /не\s+мог[уёе][а-я]*\s+не\s+/i.test(String(sourceRu || ""));
  if (hasDoubleNegationRu) {
    const invertedNegative = /(^|[^不])不同意|反对|拒绝同意/.test(cand) && !/不能不|不得不|无法不|完全同意/.test(cand);
    if (invertedNegative) {
      return { passed: false, reason: "double_negation_inverted" };
    }
  }
  const exactMatch = refs.some((r) => r === cand);
  return {
    passed: exactMatch || (hasDoubleNegationRu && /不能不|不得不|完全同意/.test(cand)),
    exactMatch,
    hasDoubleNegationRu,
  };
}
