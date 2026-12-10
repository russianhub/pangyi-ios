const ACUTE_ACCENT_RE = /\u0301/g;

export function normalizeRussian(input) {
  return input
    .replace(ACUTE_ACCENT_RE, "")
    .normalize("NFC")
    .trim()
    .toLowerCase();
}

export function foldYo(normalized) {
  return normalized.replace(/ё/g, "е");
}

const PREP_CASE_RULES = new Map([
  ["к", ["dat"]],
  ["ко", ["dat"]],
  ["из", ["gen"]],
  ["изо", ["gen"]],
  ["от", ["gen"]],
  ["ото", ["gen"]],
  ["до", ["gen"]],
  ["без", ["gen"]],
  ["у", ["gen"]],
  ["для", ["gen"]],
  ["около", ["gen"]],
  ["после", ["gen"]],
  ["о", ["pre"]],
  ["об", ["pre"]],
  ["обо", ["pre"]],
  ["при", ["pre"]],
  ["с", ["ins", "gen"]],
  ["со", ["ins", "gen"]],
  ["над", ["ins"]],
  ["под", ["ins", "acc"]],
  ["перед", ["ins"]],
  ["между", ["ins"]],
  ["в", ["acc", "pre"]],
  ["во", ["acc", "pre"]],
  ["на", ["acc", "pre"]]
]);

const PLURAL_SUBJECTS = new Set(["они", "мы", "вы", "люди", "студенты", "друзья", "дети", "результаты"]);
const FEM_SUBJECTS = new Set(["она", "мама", "сестра", "девушка", "подруга", "кошка", "собака"]);
const DRINK_OBJECTS = new Set(["воду", "чай", "кофе", "молоко", "сок", "вино", "пиво"]);
const SAW_OBJECT_CUES = new Set([
  "острая", "тупая", "ручная", "бензиновая", "электрическая",
  "пилить", "бревно", "лежит", "лежала", "лежат", "инструмент"
]);
const LOCK_CUES = new Set(["сломался", "закрыть", "открыть", "ключ", "ключа", "дверь", "двери", "повесить", "врезной", "навесной"]);
const CASTLE_CUES = new Set(["старинный", "старый", "древний", "королевский", "средневековый", "крепость", "башня", "рыцарь", "дворец", "горе", "горы", "холме"]);
const PLURAL_DETERMINERS = new Set(["все", "эти", "те", "наши", "ваши", "мои", "твои", "многие", "некоторые"]);

function tokenizeRussianWords(sentence) {
  if (!sentence || typeof sentence !== "string") return [];
  const clean = normalizeRussian(sentence);
  const matches = clean.match(/[а-яё]+(?:-[а-яё]+)*/g);
  return matches ? matches.map(foldYo) : [];
}

/**
 * 基于前后文规则对候选词条重排序（保留全部候选，绝不隐藏歧义次选）
 */
export function rankCandidatesWithContext(candidates, query, contextSentence) {
  const normQuery = foldYo(normalizeRussian(query));
  const words = tokenizeRussianWords(contextSentence);
  const targetIdx = words.indexOf(normQuery);

  const prev1 = targetIdx > 0 ? words[targetIdx - 1] : null;
  const prev2 = targetIdx > 1 ? words[targetIdx - 2] : null;
  const next1 = targetIdx >= 0 && targetIdx + 1 < words.length ? words[targetIdx + 1] : null;
  const windowWords = new Set(
    targetIdx >= 0
      ? words.slice(Math.max(0, targetIdx - 4), Math.min(words.length, targetIdx + 5))
      : words
  );

  const scored = candidates.map((item) => {
    const rank = typeof item.frequencyRank === "number" ? item.frequencyRank : 1000;
    let score = Math.max(0, 20 - rank / 100);

    const tags = new Set(item.gramTags || []);
    const pos = item.pos || "";
    const stress = item.stressedLemma || item.stress || "";

    if (targetIdx >= 0) {
      // 1. 前置词支配格规则（检查紧邻前1词或前2词）
      const prep = PREP_CASE_RULES.has(prev1) ? prev1 : (PREP_CASE_RULES.has(prev2) ? prev2 : null);
      if (prep) {
        const expectedCases = PREP_CASE_RULES.get(prep);
        if (expectedCases.some((c) => tags.has(c))) {
          score += 45;
        } else if (tags.has("nom")) {
          score -= 15;
        }
      }

      // 2. 形容词阴性斜格修饰语一致性（如 "прочной стали"）
      if (prev1 && /(ой|ей)$/.test(prev1) && tags.has("noun") && tags.has("fem")) {
        score += 35;
      }

      // 3. 复数主语 + 动词过去时复数（如 "Они стали..." / "Мы стали..."）
      if ((prev1 && PLURAL_SUBJECTS.has(prev1)) || (prev2 && PLURAL_SUBJECTS.has(prev2))) {
        if (pos === "verb" && tags.has("pl")) {
          score += 50;
        }
      }

      // 4. "пила" 歧义：动词过去时阴性 vs 名词“锯”
      if (normQuery === "пила") {
        if ((prev1 && FEM_SUBJECTS.has(prev1)) || (next1 && DRINK_OBJECTS.has(next1))) {
          if (pos === "verb" && tags.has("fem")) score += 55;
        }
        if ([...windowWords].some((w) => SAW_OBJECT_CUES.has(w))) {
          if (pos === "noun") score += 55;
        }
      }

      // 5. "замок" 歧义：замо́к (锁) vs за́мок (城堡)
      if (normQuery === "замок") {
        if ([...windowWords].some((w) => LOCK_CUES.has(w)) && stress.includes("о\u0301")) {
          score += 55;
        }
        if ([...windowWords].some((w) => CASTLE_CUES.has(w)) && stress.includes("а\u0301")) {
          score += 55;
        }
      }

      // 6. "окна" 歧义：属格单数 (окна́) vs 主/宾格复数 (о́кна)
      if (normQuery === "окна") {
        if (prep && PREP_CASE_RULES.get(prep).includes("gen") && tags.has("sg") && tags.has("gen")) {
          score += 50;
        }
        const hasPluralCue =
          (prev1 && (PLURAL_DETERMINERS.has(prev1) || /(ие|ые)$/.test(prev1))) ||
          (next1 && /(ты|ны|ли)$/.test(next1));
        if (hasPluralCue && tags.has("pl")) {
          score += 50;
        }
      }
    }

    return { item, score };
  });

  scored.sort((a, b) => b.score - a.score);
  return scored.map((s) => s.item);
}
