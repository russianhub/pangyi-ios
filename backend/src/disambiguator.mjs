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
  ["вдоль", ["gen"]],
  ["возле", ["gen"]],
  ["вокруг", ["gen"]],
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
  ["в", ["pre", "acc"]],
  ["во", ["pre", "acc"]],
  ["на", ["pre", "acc"]]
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
const PLURAL_DETERMINERS = new Set(["все", "эти", "те", "наши", "ваши", "мои", "твои", "многие", "некоторые", "новые", "широкие", "красивые", "высокие"]);
const GENITIVE_NEGATION_CUES = new Set(["нет", "не", "без", "краю", "край", "середины", "берега", "начала", "конца"]);
const GENITIVE_SG_MODIFIERS = new Set(["этой", "своей", "моей", "твоей", "нашей", "вашей", "новой", "старой"]);
const PREPOSITIONAL_LOC_VERBS = new Set(["пишет", "читает", "живет", "работает", "проходит", "находится", "лежит", "сидит", "стоит"]);

// Semantic cues for classic Russian homographs
const TORMENT_CUES = new Set(["испытал", "испытывал", "сильную", "боль", "страдание", "страдания", "душевную", "тяжелую"]);
const FLOUR_CUES = new Set(["купили", "купить", "белую", "пшеничную", "ржаную", "тесто", "хлеб", "пирог", "блины", "мешок"]);
const COST_CUES = new Set(["сколько", "рублей", "рубля", "дорого", "дешево", "цена", "цены", "подороже", "подешевле"]);
const STAND_CUES = new Set(["углу", "угла", "рядом", "около", "аптека", "стол", "шкаф", "дом", "здание", "памятник", "дерево"]);
const HOME_ADV_VERBS = new Set(["сидит", "сижу", "сидел", "остался", "остаться", "был", "была", "были", "работает", "ждет", "находится"]);
const SQUIRREL_CUES = new Set(["лесу", "лес", "бегают", "прыгают", "дереве", "деревьям", "орехи", "парке", "хвост"]);
const PROTEIN_CUES = new Set(["яйце", "яйца", "пище", "жиры", "углеводы", "молоке", "мясе", "питании", "организме"]);
const INVOICE_CUES = new Set(["выставили", "выставить", "оплату", "оплатить", "оплачен", "фактура", "договор", "поставку"]);
const BANK_ACCOUNT_CUES = new Set(["деньги", "поступили", "перевод", "перевести", "банк", "банковский", "расчетный", "открыть", "пополнить"]);

function tokenizeRussianWords(sentence) {
  if (!sentence || typeof sentence !== "string") return [];
  const clean = normalizeRussian(sentence);
  const matches = clean.match(/[а-яё]+(?:-[а-яё]+)*/g);
  return matches ? matches.map(foldYo) : [];
}

/**
 * 基于俄语语法支配格、修饰语一致与语义场规则对候选词条重排序（保留全部候选，绝不隐藏歧义次选）
 */
export function rankCandidatesWithContext(candidates, query, contextSentence) {
  const normQuery = foldYo(normalizeRussian(query));
  const words = tokenizeRussianWords(contextSentence);
  const targetIdx = words.indexOf(normQuery);

  const prev1 = targetIdx > 0 ? words[targetIdx - 1] : null;
  const prev2 = targetIdx > 1 ? words[targetIdx - 2] : null;
  const prev3 = targetIdx > 2 ? words[targetIdx - 3] : null;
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
    const stress = item.stress || item.stressedLemma || "";

    if (targetIdx >= 0) {
      // 1. 前置词支配格规则（检查紧邻前1词、前2词，或双形容词修饰时的前3词）
      const ADJ_MOD_RE = /(ой|ей|ого|его|ому|ему|ым|им|ую|юю|ых|их|ыми|ими|ая|яя|ое|ее|ые|ие)$/;
      const prep = PREP_CASE_RULES.has(prev1)
        ? prev1
        : (PREP_CASE_RULES.has(prev2)
          ? prev2
          : (PREP_CASE_RULES.has(prev3) && prev1 && prev2 && ADJ_MOD_RE.test(prev1) && ADJ_MOD_RE.test(prev2)
            ? prev3
            : null));
      if (prep) {
        const expectedCases = PREP_CASE_RULES.get(prep);
        if (expectedCases.some((c) => tags.has(c))) {
          score += 45;
          // 对于 в/на 双向格前置词，静态位置动词优先前置格 (pre)
          if ((prep === "в" || prep === "во" || prep === "на") && tags.has("pre")) {
            if ([...windowWords].some((w) => PREPOSITIONAL_LOC_VERBS.has(w))) {
              score += 25;
            }
          }
        } else if (tags.has("nom")) {
          score -= 15;
        }
      }

      // 2. 否定属格 / 属格修饰语一致性（нет / не чувствую / свободного / этой / своей / по краю）
      const hasGenModifier =
        (prev1 && (/(ого|его)$/.test(prev1) || GENITIVE_SG_MODIFIERS.has(prev1) || GENITIVE_NEGATION_CUES.has(prev1))) ||
        (prev2 && GENITIVE_NEGATION_CUES.has(prev2)) ||
        (windowWords.has("нет") && !prep);
      if (hasGenModifier && tags.has("gen") && tags.has("sg")) {
        score += 55;
      }
      // 形容词阴性斜格修饰语（如 "прочной стали", "новой тетради"）
      if (prev1 && /(ой|ей)$/.test(prev1) && tags.has("fem")) {
        if (prep && PREP_CASE_RULES.get(prep)?.includes("pre") && tags.has("pre")) {
          score += 45;
        } else if (tags.has("gen") && !prep) {
          score += 35;
        }
      }

      // 3. 复数限定词 / 复数形容词 / 复数短尾形动词一致性（все / эти / новые / красивые / широкие / открыты / заняты / построены）
      const hasPluralCue =
        (prev1 && (PLURAL_DETERMINERS.has(prev1) || /(ие|ые)$/.test(prev1))) ||
        (next1 && /(ты|ны|ли|ют|ят)$/.test(next1)) ||
        [...windowWords].some((w) => /(ены|аны|ыты|ены)$/.test(w));
      if (hasPluralCue && tags.has("pl")) {
        score += 60;
      }

      // 4. 复数主语 + 动词过去时复数（如 "Мы стали..."）
      if ((prev1 && PLURAL_SUBJECTS.has(prev1)) || (prev2 && PLURAL_SUBJECTS.has(prev2))) {
        if (pos === "verb" && tags.has("pl")) {
          score += 50;
        }
      }

      // 5. 比较级规则："чем" 提示形容词比较级（如 "Эта улица уже, чем проспект."）
      if (next1 === "чем" || windowWords.has("чем")) {
        if (tags.has("comp") || pos === "adj") {
          score += 65;
        }
      } else if (normQuery === "уже" && (tags.has("adv") || pos === "adv")) {
        score += 35;
      }

      // 6. 位置副词 "до́ма"（在家）vs 复数名词 "дома́"（房屋）
      if (normQuery === "дома") {
        if ([...windowWords].some((w) => HOME_ADV_VERBS.has(w)) && (tags.has("adv") || stress.includes("о\u0301"))) {
          score += 65;
        }
        if (hasPluralCue && tags.has("pl")) {
          score += 65;
        }
      }

      // 7. 经典俄语同形异义词语义场消歧
      if (normQuery === "пила") {
        if ((prev1 && FEM_SUBJECTS.has(prev1)) || (next1 && DRINK_OBJECTS.has(next1))) {
          if (pos === "verb" && tags.has("fem")) score += 55;
        }
        if ([...windowWords].some((w) => SAW_OBJECT_CUES.has(w))) {
          if (pos === "noun") score += 55;
        }
      }

      if (normQuery === "замок") {
        if ([...windowWords].some((w) => LOCK_CUES.has(w)) && stress.includes("о\u0301")) {
          score += 55;
        }
        if ([...windowWords].some((w) => CASTLE_CUES.has(w)) && stress.includes("а\u0301")) {
          score += 55;
        }
      }

      if (normQuery === "муку") {
        if ([...windowWords].some((w) => TORMENT_CUES.has(w)) && stress.startsWith("му\u0301")) {
          score += 65;
        }
        if ([...windowWords].some((w) => FLOUR_CUES.has(w)) && stress.endsWith("у\u0301")) {
          score += 65;
        }
      }

      if (normQuery === "стоит") {
        if ([...windowWords].some((w) => COST_CUES.has(w)) && stress.includes("о\u0301")) {
          score += 65;
        }
        if ([...windowWords].some((w) => STAND_CUES.has(w)) && stress.includes("и\u0301")) {
          score += 65;
        }
      }

      if (normQuery === "белки") {
        if ([...windowWords].some((w) => SQUIRREL_CUES.has(w)) && stress.includes("е\u0301")) {
          score += 65;
        }
        if ([...windowWords].some((w) => PROTEIN_CUES.has(w)) && stress.includes("и\u0301")) {
          score += 65;
        }
      }

      if (normQuery === "счет") {
        if ([...windowWords].some((w) => INVOICE_CUES.has(w)) && tags.has("invoice")) {
          score += 65;
        }
        if ([...windowWords].some((w) => BANK_ACCOUNT_CUES.has(w)) && tags.has("bank")) {
          score += 65;
        }
      }
    }

    return { item, score };
  });

  scored.sort((a, b) => b.score - a.score);
  return scored.map((s) => s.item);
}
