/**
 * C08 / D06 — Russian Accent Integrity, Yo-Stress Hints & Offline Lexicon Search Engine.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

const COMBINING_MARKS_RE = /[\u0300-\u036f]+/g;
const CYRILLIC_RE = /[\u0400-\u04ff]/g;
const HAN_RE = /[\p{Script=Han}]/gu;

/**
 * C08-02: Delete the last full user-perceived character (base char + combining marks like U+0301).
 */
export function removeLastGrapheme(text) {
  const s = String(text || "");
  if (!s) return "";
  // Strip trailing combining marks (e.g. U+0301 acute accent) + preceding base code point
  const stripped = s.replace(/[\u0300-\u036f]+$/g, "");
  if (!stripped) return "";
  const cps = Array.from(stripped);
  cps.pop();
  return cps.join("");
}

/**
 * C08-07: Preserve ё/Ё and indicate that ё typically carries word stress.
 */
export function analyzeYoStress(word) {
  const display = String(word || "").trim();
  const hasYo = /[ёЁ]/.test(display);
  return {
    display,
    hasYo,
    hint: hasYo ? "字母 ё 通常承载单词重音，拼写与展示时应保留。" : "",
  };
}

/**
 * C08-12 / D06-04: Clean outer whitespace, keep internal single spaces for phrases,
 * strip combining acute marks and normalize ё→е strictly for search matching.
 */
export function cleanSearchQuery(query) {
  return String(query || "").trim().replace(/\s+/g, " ");
}

export function normalizeSearchKey(query) {
  return cleanSearchQuery(query)
    .toLowerCase()
    .replace(COMBINING_MARKS_RE, "")
    .replace(/ё/g, "е");
}

/**
 * D06-03: Detect default search direction from Cyrillic vs Han characters; manual override wins.
 */
export function detectSearchDirection(query, override = null) {
  const ov = String(override || "").trim().toLowerCase();
  if (ov === "ru-zh" || ov === "zh-ru") return ov;
  const s = String(query || "");
  const ruCount = (s.match(CYRILLIC_RE) || []).length;
  const zhCount = (s.match(HAN_RE) || []).length;
  if (zhCount > ruCount) return "zh-ru";
  return "ru-zh";
}

/**
 * C08-08: Accent-contrast multiple-choice item for за́мок vs замо́к.
 */
export function getAccentContrastQuiz() {
  return [
    {
      id: "accent-zamok-castle",
      prompt: "Мы увидели старый ____ на горе.（我们在山上看到了一座古老的城堡。）",
      options: ["за́мок", "замо́к"],
      answer: "за́мок",
      explanation: "重音在第一音节 за́мок 表示「城堡」，在第二音节 замо́к 表示「锁」。",
    },
    {
      id: "accent-zamok-lock",
      prompt: "На двери сломался ____.（门上的锁坏了。）",
      options: ["за́мок", "замо́к"],
      answer: "замо́к",
      explanation: "表示「锁」时重音位于第二音节 замо́к。",
    },
  ];
}

/**
 * D06 / C08-12: Offline lexicon search ignoring combining accents & ё/е while preserving display forms.
 */
export function searchLexiconEntries(entries = [], query = "", { limit = 20, offset = 0, direction = null } = {}) {
  const cleaned = cleanSearchQuery(query);
  if (!cleaned || cleaned.length > 120) {
    return { direction: detectSearchDirection(cleaned, direction), cleanedQuery: cleaned, total: 0, results: [] };
  }
  const key = normalizeSearchKey(cleaned);
  const dir = detectSearchDirection(cleaned, direction);
  const scored = [];

  for (const item of entries || []) {
    if (!item || typeof item !== "object") continue;
    const ruDisplay = String(item.ru || item.word || item.lemma || "").trim();
    const zhDisplay = String(item.zh || item.gloss || item.meaning || "").trim();
    const ruKey = normalizeSearchKey(ruDisplay);
    const zhKey = normalizeSearchKey(zhDisplay);
    const primary = dir === "zh-ru" ? zhKey : ruKey;
    const secondary = dir === "zh-ru" ? ruKey : zhKey;

    let rank = 0;
    if (primary === key) rank = 100;
    else if (primary.startsWith(key)) rank = 70;
    else if (primary.includes(key)) rank = 40;
    else if (secondary === key) rank = 30;
    else if (secondary.includes(key)) rank = 15;

    if (rank > 0) {
      scored.push({
        rank,
        entry: {
          ...item,
          displayRu: ruDisplay,
          displayZh: zhDisplay,
        },
      });
    }
  }

  scored.sort((a, b) => b.rank - a.rank || String(a.entry.id || a.entry.displayRu).localeCompare(String(b.entry.id || b.entry.displayRu)));
  const safeOffset = Math.max(0, Math.floor(Number(offset) || 0));
  const safeLimit = Math.min(Math.max(1, Math.floor(Number(limit) || 20)), 100);
  return {
    direction: dir,
    cleanedQuery: cleaned,
    total: scored.length,
    results: scored.slice(safeOffset, safeOffset + safeLimit).map((s) => s.entry),
  };
}
