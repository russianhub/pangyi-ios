/**
 * Batches C01 / C04 / D01 — Russian Alphabet, Numeral Agreement & Homograph Disambiguation
 * Zero external dependencies, zero network cost.
 */

export const RUSSIAN_ALPHABET_33 = [..."абвгдеёжзийклмнопрстуфхцчшщъыьэюя"];
const VOWELS = new Set([..."аеёиоуыэюя"]);
const SIGNS = new Set(["ъ", "ь"]);

export function classifyRussianLetter(ch) {
  const c = String(ch || "").toLowerCase();
  if (!RUSSIAN_ALPHABET_33.includes(c)) return "non_russian";
  if (VOWELS.has(c)) return "vowel";
  if (SIGNS.has(c)) return "sign";
  return "consonant";
}

/**
 * C04: Choose exact Russian noun form after cardinal numeral (11–14 teen override included).
 */
export function selectNumeralNounForm(count, [one, few, many]) {
  const abs = Math.abs(Math.floor(Number(count) || 0));
  const lastTwo = abs % 100;
  const last = abs % 10;
  if (lastTwo >= 11 && lastTwo <= 14) return many;
  if (last === 1) return one;
  if (last >= 2 && last <= 4) return few;
  return many;
}

const HOMOGRAPHS = {
  замок: [
    { stressed: "за́мок", meaningZh: "城堡", cues: /(башн|крепост|рыцар|корол|стен|старин)/i },
    { stressed: "замо́к", meaningZh: "门锁/锁", cues: /(ключ|двер|закр|откр|встав|слом)/i },
  ],
  мука: [
    { stressed: "му́ка", meaningZh: "痛苦/折磨", cues: /(адск|терпе|боль|душев|страдан)/i },
    { stressed: "мука́", meaningZh: "面粉", cues: /(хлеб|тест|пирог|печ|килограмм|пшенич)/i },
  ],
  плачу: [
    { stressed: "пла́чу", meaningZh: "我哭泣", cues: /(боль|слёз|слез|гор|обид|груст)/i },
    { stressed: "плачу́", meaningZh: "我付款", cues: /(билет|деньг|рубл|карт|счёт|счет|заказ)/i },
  ],
  стали: [
    { stressed: "ста́ли", meaningZh: "成为/开始（动词过去复）", cues: /(мы|они|вы|друзь|жить|работ|учит|читать)/i },
    { stressed: "ста́ли", meaningZh: "钢材（名词二格）", cues: /(из\s+стали|завод|тонн|прочн|нержаве)/i },
  ],
};

/**
 * D01: Context-aware Russian homograph disambiguator (preserves all senses when isolated).
 */
export function disambiguateHomograph(word, contextText = "") {
  const key = String(word || "").replace(/\u0301/g, "").toLowerCase().trim();
  const senses = HOMOGRAPHS[key];
  if (!senses) return { word: key, ambiguous: false, candidates: [], selected: null };
  const ctx = String(contextText || "").replace(/\u0301/g, "");
  const matched = ctx ? senses.filter((s) => s.cues.test(ctx)) : [];
  if (matched.length === 1) {
    return { word: key, ambiguous: false, selected: matched[0], candidates: senses };
  }
  return { word: key, ambiguous: true, selected: null, candidates: senses };
}
