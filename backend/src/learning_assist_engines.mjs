/**
 * Stages 47, 48 & 52 — Pure Offline Learning Assist Engines
 * - Stage 47: Evidence-based Russian essay reviewer (rule checks + rationale)
 * - Stage 48: Russian complex sentence clause & preposition-case analyzer
 * - Stage 52: Deterministic speaking scenario dialogue state machine
 * Zero external dependencies, zero network cost, Cyrillic-safe regexes.
 */

const STRESS_MARK_RE = /\u0301/g;

function stripStress(text) {
  return String(text || "").replace(STRESS_MARK_RE, "");
}

function foldYo(text) {
  return text.replace(/ё/g, "е");
}

function normalizeForMatch(text) {
  return foldYo(stripStress(text).toLowerCase())
    .replace(/[.,!?;:«»"'()[\]{}—–\-]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

const ORTHO_RULES = [
  {
    id: "ortho_zhi_shi",
    pattern: /(?:^|[^а-яё])([а-яё]*(?:жы|шы)[а-яё]*)/gi,
    severity: "high",
    reasonZh: "俄语正字法规定：жи、ши 一律写 и，不写 ы。",
    fix: (w) => w.replace(/жы/gi, "жи").replace(/шы/gi, "ши"),
  },
  {
    id: "ortho_cha_scha",
    pattern: /(?:^|[^а-яё])([а-яё]*(?:чя|щя)[а-яё]*)/gi,
    severity: "high",
    reasonZh: "俄语正字法规定：ча、ща 一律写 а，不写 я。",
    fix: (w) => w.replace(/чя/gi, "ча").replace(/щя/gi, "ща"),
  },
  {
    id: "ortho_chu_schu",
    pattern: /(?:^|[^а-яё])([а-яё]*(?:чю|щю)[а-яё]*)/gi,
    severity: "high",
    reasonZh: "俄语正字法规定：чу、щу 一律写 у，不写 ю。",
    fix: (w) => w.replace(/чю/gi, "чу").replace(/щю/gi, "щу"),
  },
];

const COMMA_CONJUNCTIONS = [
  { phrase: "потому что", ruleId: "punct_potomu_chto", label: "因果从句连词 потому что 前通常需加逗号。" },
  { phrase: "чтобы", ruleId: "punct_chtoby", label: "目的从句连词 чтобы 前通常需加逗号。" },
  { phrase: "который", ruleId: "punct_kotoryi", label: "定语从句关联词 который 及其变格前通常需加逗号。" },
  { phrase: "которая", ruleId: "punct_kotoryi", label: "定语从句关联词 которая 前通常需加逗号。" },
  { phrase: "которое", ruleId: "punct_kotoryi", label: "定语从句关联词 которое 前通常需加逗号。" },
  { phrase: "которые", ruleId: "punct_kotoryi", label: "定语从句关联词 которые 前通常需加逗号。" },
  { phrase: "хотя", ruleId: "punct_hotya", label: "让步连词 хотя 前通常需加逗号。" },
  { phrase: "но", ruleId: "punct_no", label: "转折并列连词 но 前需加逗号。" },
];

/**
 * Stage 47: Offline Russian Essay Reviewer with explicit rule evidence & suggestions.
 */
export function reviewRussianEssay(text) {
  const raw = String(text || "").trim();
  if (!raw) {
    return { score: 0, stats: { words: 0, sentences: 0, paragraphs: 0 }, issues: [], summaryZh: "请先输入俄语作文内容。" };
  }

  const clean = stripStress(raw);
  const words = clean.match(/[а-яёa-z]+(?:-[а-яёa-z]+)*/gi) || [];
  const sentences = clean.split(/[.!?]+/).map((s) => s.trim()).filter(Boolean);
  const paragraphs = clean.split(/\n+/).map((p) => p.trim()).filter(Boolean);
  const issues = [];

  // 1. Orthography rules (жи/ши, ча/ща, чу/щу)
  for (const rule of ORTHO_RULES) {
    rule.pattern.lastIndex = 0;
    let m;
    while ((m = rule.pattern.exec(clean)) !== null) {
      const bad = m[1];
      issues.push({
        ruleId: rule.id,
        severity: rule.severity,
        excerpt: bad,
        suggestion: rule.fix(bad),
        reasonZh: rule.reasonZh,
      });
    }
  }

  // 2. Mixed Latin homoglyphs inside Cyrillic words
  const mixedTokens = clean.match(/[а-яё]+[a-z]+[а-яёa-z]*|[a-z]+[а-яё]+[а-яёa-z]*/gi) || [];
  for (const tok of mixedTokens) {
    issues.push({
      ruleId: "mixed_latin_cyrillic",
      severity: "high",
      excerpt: tok,
      suggestion: "请切换为纯俄语西里尔键盘重输入该词",
      reasonZh: "检测到同一单词中混用了拉丁字母与西里尔字母，容易导致拼写判错。",
    });
  }

  // 3. Adjacent duplicate word
  const dupRe = /(?:^|[^а-яё])([а-яё]{1,})\s+\1(?=[^а-яё]|$)/gi;
  let dup;
  while ((dup = dupRe.exec(clean)) !== null) {
    issues.push({
      ruleId: "duplicate_word",
      severity: "medium",
      excerpt: `${dup[1]} ${dup[1]}`,
      suggestion: dup[1],
      reasonZh: "检测到相邻重复词，建议删去多余重复。",
    });
  }

  // 4. Missing comma before common subordinate/adversative conjunctions
  for (const c of COMMA_CONJUNCTIONS) {
    const re = new RegExp(`([^,;.!?\\n—\\s]\\s+)(${c.phrase})(?=[\\s,.;!?]|$)`, "gi");
    let m;
    while ((m = re.exec(clean)) !== null) {
      issues.push({
        ruleId: c.ruleId,
        severity: "medium",
        excerpt: `${m[1].trim()} ${m[2]}`,
        suggestion: `${m[1].trim()}, ${m[2]}`,
        reasonZh: c.label,
      });
    }
  }

  // 5. Readability: overly long sentence (> 32 words)
  for (const s of sentences) {
    const sWords = s.match(/[а-яёa-z]+/gi) || [];
    if (sWords.length > 32) {
      issues.push({
        ruleId: "long_sentence",
        severity: "low",
        excerpt: `${sWords.slice(0, 6).join(" ")}...（共 ${sWords.length} 词）`,
        suggestion: "建议拆分为 2 句短句",
        reasonZh: "单句长度超过 32 词，易造成语法一致错误与阅读负担。",
      });
    }
  }

  const penalty = issues.reduce((acc, item) => {
    if (item.severity === "high") return acc + 12;
    if (item.severity === "medium") return acc + 6;
    return acc + 3;
  }, 0);
  const score = Math.max(0, 100 - penalty);

  return {
    score,
    stats: {
      words: words.length,
      sentences: sentences.length,
      paragraphs: paragraphs.length,
    },
    issues,
    summaryZh:
      issues.length === 0
        ? "未发现基础正字法、标点或混拼问题，表达结构清晰。"
        : `共发现 ${issues.length} 处可优化项，请优先修正高优先级拼写与标点问题。`,
  };
}

const CLAUSE_MARKERS = [
  { regex: /^(потому что|так как|из-за того что)(?=[\s,.;!?]|$)/i, type: "causal", labelZh: "原因从句" },
  { regex: /^(чтобы|для того чтобы)(?=[\s,.;!?]|$)/i, type: "purpose", labelZh: "目的从句" },
  { regex: /^(если)(?=[\s,.;!?]|$)/i, type: "conditional", labelZh: "条件从句" },
  { regex: /^(хотя|несмотря на то что)(?=[\s,.;!?]|$)/i, type: "concessive", labelZh: "让步从句" },
  { regex: /^(когда|пока|после того как)(?=[\s,.;!?]|$)/i, type: "temporal", labelZh: "时间从句" },
  { regex: /^(котор(?:ый|ая|ое|ые|ого|ой|ому|ую|ым|ых|ом|ыми))(?=[\s,.;!?]|$)/i, type: "relative", labelZh: "定语从句" },
  { regex: /^(но|а|однако)(?=[\s,.;!?]|$)/i, type: "adversative", labelZh: "转折分句" },
  { regex: /^(что)(?=[\s,.;!?]|$)/i, type: "complement", labelZh: "补语/陈述从句" },
];

const PREP_CASE_MAP = [
  { prep: "без", cases: ["genitive"], labelZh: "二格（无/没有）" },
  { prep: "для", cases: ["genitive"], labelZh: "二格（为了）" },
  { prep: "до", cases: ["genitive"], labelZh: "二格（直到/之前）" },
  { prep: "из", cases: ["genitive"], labelZh: "二格（从…里面）" },
  { prep: "от", cases: ["genitive"], labelZh: "二格（从…处/距）" },
  { prep: "после", cases: ["genitive"], labelZh: "二格（在…之后）" },
  { prep: "у", cases: ["genitive"], labelZh: "二格（在…旁/有）" },
  { prep: "к", cases: ["dative"], labelZh: "三格（朝向/到…处）" },
  { prep: "по", cases: ["dative"], labelZh: "三格（沿着/按照）" },
  { prep: "в", cases: ["accusative", "prepositional"], labelZh: "四格（方向）/ 六格（位置）" },
  { prep: "на", cases: ["accusative", "prepositional"], labelZh: "四格（方向）/ 六格（位置）" },
  { prep: "через", cases: ["accusative"], labelZh: "四格（穿过/经过…时间）" },
  { prep: "про", cases: ["accusative"], labelZh: "四格（关于，偏口语）" },
  { prep: "с", cases: ["instrumental", "genitive"], labelZh: "五格（和…一起）/ 二格（从…下来）" },
  { prep: "между", cases: ["instrumental"], labelZh: "五格（在…之间）" },
  { prep: "над", cases: ["instrumental"], labelZh: "五格（在…上方）" },
  { prep: "перед", cases: ["instrumental"], labelZh: "五格（在…前面/之前）" },
  { prep: "о", cases: ["prepositional"], labelZh: "六格（关于）" },
  { prep: "об", cases: ["prepositional"], labelZh: "六格（关于，元音前）" },
  { prep: "при", cases: ["prepositional"], labelZh: "六格（在…条件下/附属于）" },
];

/**
 * Stage 48: Offline Russian complex sentence clause & preposition-case analyzer.
 */
export function analyzeRussianSentence(sentence) {
  const clean = stripStress(String(sentence || "").trim());
  if (!clean) {
    return { complexity: "empty", clauseCount: 0, tokenCount: 0, clauses: [], prepositions: [] };
  }

  const rawClauses = clean
    .split(/[,;]+/)
    .map((c) => c.replace(/[.!?]+$/, "").trim())
    .filter(Boolean);

  const clauses = rawClauses.map((text, idx) => {
    const matched = CLAUSE_MARKERS.find((m) => m.regex.test(text));
    return {
      index: idx + 1,
      text,
      type: matched ? matched.type : "main",
      labelZh: matched ? matched.labelZh : "主句/独立分句",
    };
  });

  const tokens = clean.toLowerCase().match(/[а-яё]+(?:-[а-яё]+)*/gi) || [];
  const prepSeen = new Set();
  const prepositions = [];
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    const info = PREP_CASE_MAP.find((p) => p.prep === t);
    if (info) {
      const nextWord = tokens[i + 1] || null;
      const key = `${t}:${nextWord || ""}`;
      if (!prepSeen.has(key)) {
        prepSeen.add(key);
        prepositions.push({
          preposition: t,
          objectToken: nextWord,
          cases: info.cases,
          labelZh: info.labelZh,
        });
      }
    }
  }

  const hasSubordinate = clauses.some((c) => c.type !== "main" && c.type !== "adversative");
  const hasAdversative = clauses.some((c) => c.type === "adversative");
  const complexity =
    clauses.length <= 1 ? "simple" : hasSubordinate ? "complex" : hasAdversative ? "compound" : "multi_clause";

  return {
    complexity,
    clauseCount: clauses.length,
    tokenCount: tokens.length,
    clauses,
    prepositions,
  };
}

/**
 * Stage 52: Deterministic speaking scenario state machine.
 */
export function startScenario(scenariosData, scenarioId) {
  const list = Array.isArray(scenariosData?.scenarios) ? scenariosData.scenarios : [];
  const sc = list.find((s) => s.id === scenarioId);
  if (!sc) throw new Error(`unknown_scenario:${scenarioId}`);
  const firstTurn = sc.turns[0];
  return {
    scenarioId: sc.id,
    titleZh: sc.titleZh,
    titleRu: sc.titleRu,
    level: sc.level,
    turnId: firstTurn.id,
    turnIndex: 0,
    totalTurns: sc.turns.length,
    partnerRu: firstTurn.partnerRu,
    partnerZh: firstTurn.partnerZh,
    options: firstTurn.options.map((o) => ({ id: o.id, sampleRu: o.sampleRu, sampleZh: o.sampleZh })),
    completed: false,
  };
}

export function evaluateScenarioTurn(scenariosData, scenarioId, turnId, { optionId = null, userText = "" } = {}) {
  const list = Array.isArray(scenariosData?.scenarios) ? scenariosData.scenarios : [];
  const sc = list.find((s) => s.id === scenarioId);
  if (!sc) throw new Error(`unknown_scenario:${scenarioId}`);
  const turnIdx = sc.turns.findIndex((t) => t.id === turnId);
  if (turnIdx === -1) throw new Error(`unknown_turn:${turnId}`);
  const turn = sc.turns[turnIdx];

  let matched = null;
  if (optionId) {
    matched = turn.options.find((o) => o.id === optionId) || null;
  } else if (userText) {
    const norm = normalizeForMatch(userText);
    const normWords = new Set(norm.split(" ").filter(Boolean));
    matched =
      turn.options.find((o) =>
        o.keywords.some((kw) => {
          const k = normalizeForMatch(kw);
          return normWords.has(k) || norm.includes(k);
        })
      ) || null;
  }

  if (!matched) {
    return {
      accepted: false,
      completed: false,
      feedbackZh: "未识别到关键表达，请尝试使用参考句式中的核心词再说一次。",
      nextTurn: null,
      suggestedSampleRu: turn.options[0]?.sampleRu || "",
    };
  }

  if (!matched.nextTurnId) {
    return {
      accepted: true,
      completed: true,
      matchedOptionId: matched.id,
      feedbackZh: matched.feedbackZh,
      nextTurn: null,
      progress: `${sc.turns.length}/${sc.turns.length}`,
    };
  }

  const nextIdx = sc.turns.findIndex((t) => t.id === matched.nextTurnId);
  const next = sc.turns[nextIdx];
  return {
    accepted: true,
    completed: false,
    matchedOptionId: matched.id,
    feedbackZh: matched.feedbackZh,
    progress: `${nextIdx + 1}/${sc.turns.length}`,
    nextTurn: {
      turnId: next.id,
      turnIndex: nextIdx,
      totalTurns: sc.turns.length,
      partnerRu: next.partnerRu,
      partnerZh: next.partnerZh,
      options: next.options.map((o) => ({ id: o.id, sampleRu: o.sampleRu, sampleZh: o.sampleZh })),
    },
  };
}
