/**
 * Batch-600 (C01–C08 & D01–D08) — Phonetics Hard/Soft Rules, Reflexive -ся/-сь,
 * Possessive Agreement, Prefixed Motion Verbs, Который Helper & Sense Grouping.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

const ALWAYS_HARD = new Set(["ж", "ш", "ц"]);
const ALWAYS_SOFT = new Set(["ч", "щ", "й"]);
const RU_VOWELS = new Set(["а", "е", "ё", "и", "о", "у", "ы", "э", "ю", "я"]);

/**
 * C01: Classify Russian consonant hardness rule.
 */
export function classifyConsonantHardness(ch = "") {
  const c = String(ch || "").trim().toLowerCase();
  if (ALWAYS_HARD.has(c)) return "always_hard";
  if (ALWAYS_SOFT.has(c)) return "always_soft";
  if (/^[бвгдзклмнпрстфх]$/.test(c)) return "paired_hard_soft";
  return "not_consonant";
}

/**
 * C07: Apply Russian reflexive suffix (-ся after consonant/ь/й, -сь after vowel).
 */
export function attachReflexiveSuffix(stem = "") {
  const s = String(stem || "").trim();
  if (!s) return "";
  const last = s.replace(/\u0301/g, "").slice(-1).toLowerCase();
  return RU_VOWELS.has(last) ? `${s}сь` : `${s}ся`;
}

/**
 * C03: Possessive pronoun agreement (мой/моя/моё/мои).
 */
export function agreePossessiveMoy(genderOrNumber = "m") {
  const g = String(genderOrNumber || "m").toLowerCase();
  if (g === "f") return "моя́";
  if (g === "n") return "моё";
  if (g === "pl") return "мои́";
  return "мой";
}

/**
 * C06: Prefixed motion verb directional glosses (при-/у-/в-/вы-/пере-).
 */
export const MOTION_PREFIX_MEANINGS = Object.freeze({
  "при-": { direction: "arrival", zh: "到达、来到（如 прийти́ / прие́хать）" },
  "у-": { direction: "departure", zh: "离开、离去（如 уйти́ / уе́хать）" },
  "в-": { direction: "into", zh: "进入内部（如 войти́ / въе́хать）" },
  "вы-": { direction: "out_of", zh: "走出、离开内部（如 вы́йти / вы́ехать）" },
  "пере-": { direction: "across", zh: "穿过、横渡（如 перейти́ / перее́хать）" },
});

/**
 * D02: Explain relative pronoun который gender/number from antecedent.
 */
export function selectKotoryiNominative(antecedentGender = "m") {
  const g = String(antecedentGender || "m").toLowerCase();
  if (g === "f") return "кото́рая";
  if (g === "n") return "кото́рое";
  if (g === "pl") return "кото́рые";
  return "кото́рый";
}

/**
 * D06 / D08: Group polysemous dictionary senses by POS without collapsing distinct meanings.
 */
export function groupDictionarySenses(senses = []) {
  const groups = new Map();
  for (const s of senses || []) {
    if (!s || !s.glossZh) continue;
    const pos = String(s.pos || "other").trim().toLowerCase();
    if (!groups.has(pos)) groups.set(pos, []);
    const list = groups.get(pos);
    if (!list.some((x) => x.glossZh === s.glossZh && x.stressed === s.stressed)) {
      list.push({ stressed: s.stressed || "", glossZh: s.glossZh, exampleRu: s.exampleRu || "" });
    }
  }
  return Object.fromEntries(groups.entries());
}
