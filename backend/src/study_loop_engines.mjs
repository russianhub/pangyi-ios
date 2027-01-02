/**
 * Stages 51, 54 & 55 — Pure Offline Study Loop Engines
 * - Stage 51: Dictation grading, word-level diff, and ё/е warning diagnostics
 * - Stage 54: Mistake book aggregation & weak-point ranking
 * - Stage 55: SM-2 spaced repetition scheduler & daily study report builder
 * Zero external dependencies, zero network cost, zero PII persistence.
 */

const STRESS_MARK_RE = /\u0301/g;
const PUNCT_RE = /[.,!?;:«»"'()[\]{}—–\-]/g;
const MS_PER_DAY = 86_400_000;

function normalizeRussianText(text, { ignorePunctuation = true, stripStress = true } = {}) {
  let out = String(text || "");
  if (stripStress) out = out.replace(STRESS_MARK_RE, "");
  out = out.toLowerCase();
  if (ignorePunctuation) out = out.replace(PUNCT_RE, " ");
  return out.replace(/\s+/g, " ").trim();
}

function foldYo(text) {
  return text.replace(/ё/g, "е");
}

function levenshtein(a, b) {
  const m = a.length;
  const n = b.length;
  if (m === 0) return n;
  if (n === 0) return m;
  let prev = new Array(n + 1);
  let curr = new Array(n + 1);
  for (let j = 0; j <= n; j++) prev[j] = j;
  for (let i = 1; i <= m; i++) {
    curr[0] = i;
    for (let j = 1; j <= n; j++) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      curr[j] = Math.min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost);
    }
    [prev, curr] = [curr, prev];
  }
  return prev[n];
}

/**
 * Stage 51: Grade a Russian dictation attempt with word-level diff & ё/е diagnostics.
 */
export function gradeDictation(expected, actual, options = {}) {
  const expNorm = normalizeRussianText(expected, options);
  const actNorm = normalizeRussianText(actual, options);
  const expWords = expNorm ? expNorm.split(" ") : [];
  const actWords = actNorm ? actNorm.split(" ") : [];

  const maxLen = Math.max(expWords.length, actWords.length, 1);
  const wordDiff = [];
  let correctWords = 0;
  let yoWarnings = 0;

  // LCS-based alignment for crisp word-level diff
  const m = expWords.length;
  const n = actWords.length;
  const dp = Array.from({ length: m + 1 }, () => new Array(n + 1).fill(0));
  for (let i = 1; i <= m; i++) {
    for (let j = 1; j <= n; j++) {
      const match = foldYo(expWords[i - 1]) === foldYo(actWords[j - 1]);
      dp[i][j] = match ? dp[i - 1][j - 1] + 1 : Math.max(dp[i - 1][j], dp[i][j - 1]);
    }
  }

  let i = m;
  let j = n;
  const aligned = [];
  while (i > 0 || j > 0) {
    if (i > 0 && j > 0 && foldYo(expWords[i - 1]) === foldYo(actWords[j - 1])) {
      const e = expWords[i - 1];
      const a = actWords[j - 1];
      if (e === a) {
        aligned.push({ op: "ok", expected: e, actual: a });
      } else {
        aligned.push({ op: "yo_mismatch", expected: e, actual: a });
        yoWarnings++;
      }
      correctWords++;
      i--;
      j--;
    } else if (i > 0 && j > 0 && dp[i][j] === dp[i - 1][j - 1]) {
      aligned.push({ op: "typo", expected: expWords[i - 1], actual: actWords[j - 1] });
      i--;
      j--;
    } else if (j > 0 && (i === 0 || dp[i][j - 1] >= dp[i - 1][j])) {
      aligned.push({ op: "extra", expected: null, actual: actWords[j - 1] });
      j--;
    } else {
      aligned.push({ op: "missing", expected: expWords[i - 1], actual: null });
      i--;
    }
  }
  aligned.reverse();
  wordDiff.push(...aligned);

  const charDistance = levenshtein(foldYo(expNorm), foldYo(actNorm));
  const charMax = Math.max(expNorm.length, actNorm.length, 1);
  const accuracyPct = Math.round(((maxLen - Math.min(maxLen, maxLen - correctWords)) / maxLen) * 100);
  const charAccuracyPct = Math.max(0, Math.round(((charMax - charDistance) / charMax) * 100));

  return {
    exactMatch: expNorm === actNorm,
    yoFoldedMatch: foldYo(expNorm) === foldYo(actNorm),
    accuracyPct: expWords.length === 0 && actWords.length === 0 ? 100 : Math.min(accuracyPct, charAccuracyPct),
    charDistance,
    yoWarnings,
    correctWords,
    totalExpectedWords: expWords.length,
    wordDiff,
  };
}

/**
 * Stage 54: Aggregate mistake records into deduplicated items & ranked weak points.
 */
export function analyzeMistakes(records = [], nowMs = Date.now()) {
  const byItem = new Map();
  const byDomain = new Map();
  const byTopic = new Map();

  for (const r of records) {
    if (!r || typeof r !== "object") continue;
    const domain = String(r.domain || "general").trim() || "general";
    const topic = String(r.topic || "misc").trim() || "misc";
    const expected = String(r.expected || "").trim();
    const itemKey = String(r.itemKey || `${domain}:${expected.toLowerCase()}`);
    const ts = Number.isFinite(Number(r.timestampMs)) ? Number(r.timestampMs) : nowMs;
    const ageDays = Math.max(0, (nowMs - ts) / MS_PER_DAY);
    const recencyWeight = Math.exp(-ageDays / 14); // 14-day half-life feel

    const prevItem = byItem.get(itemKey) || {
      itemKey,
      domain,
      topic,
      expected,
      lastActual: "",
      wrongCount: 0,
      lastWrongAt: 0,
      severity: 0,
    };
    prevItem.wrongCount += 1;
    if (ts >= prevItem.lastWrongAt) {
      prevItem.lastWrongAt = ts;
      prevItem.lastActual = String(r.actual || "").trim();
    }
    prevItem.severity = Number((prevItem.severity + 1 + recencyWeight).toFixed(3));
    byItem.set(itemKey, prevItem);

    byDomain.set(domain, (byDomain.get(domain) || 0) + 1);
    const topicKey = `${domain}::${topic}`;
    const prevTopic = byTopic.get(topicKey) || { domain, topic, count: 0, severity: 0 };
    prevTopic.count += 1;
    prevTopic.severity = Number((prevTopic.severity + 1 + recencyWeight).toFixed(3));
    byTopic.set(topicKey, prevTopic);
  }

  const weakDomains = [...byDomain.entries()]
    .map(([domain, count]) => ({ domain, count }))
    .sort((a, b) => b.count - a.count || a.domain.localeCompare(b.domain));

  const weakTopics = [...byTopic.values()].sort(
    (a, b) => b.severity - a.severity || b.count - a.count
  );

  const reviewQueue = [...byItem.values()].sort(
    (a, b) => b.severity - a.severity || b.lastWrongAt - a.lastWrongAt
  );

  return {
    totalMistakes: records.length,
    uniqueItems: reviewQueue.length,
    weakDomains,
    weakTopics,
    reviewQueue,
  };
}

/**
 * Stage 55 (part A): SM-2 Spaced Repetition Scheduler.
 * quality: 0 (blackout) .. 5 (perfect recall)
 */
export function scheduleNextReview(card = {}, quality = 3, nowMs = Date.now()) {
  const q = Math.max(0, Math.min(5, Math.round(Number(quality) || 0)));
  let repetitions = Math.max(0, Number(card.repetitions) || 0);
  let intervalDays = Math.max(0, Number(card.intervalDays) || 0);
  let easeFactor = Number.isFinite(Number(card.easeFactor)) ? Number(card.easeFactor) : 2.5;

  if (q < 3) {
    repetitions = 0;
    intervalDays = 1;
  } else {
    if (repetitions === 0) intervalDays = 1;
    else if (repetitions === 1) intervalDays = 6;
    else intervalDays = Math.max(1, Math.round(intervalDays * easeFactor));
    repetitions += 1;
  }

  easeFactor = easeFactor + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02));
  if (easeFactor < 1.3) easeFactor = 1.3;
  easeFactor = Number(easeFactor.toFixed(2));

  return {
    repetitions,
    intervalDays,
    easeFactor,
    nextReviewAt: nowMs + intervalDays * MS_PER_DAY,
    lastQuality: q,
  };
}

function toIsoDay(ms) {
  return new Date(ms).toISOString().slice(0, 10);
}

/**
 * Stage 55 (part B): Daily study report & consecutive streak calculator.
 */
export function buildDailyStudyReport(events = [], nowMs = Date.now(), dailyGoalMinutes = 15) {
  const todayStr = toIsoDay(nowMs);
  const goal = Math.max(1, Number(dailyGoalMinutes) || 15);
  let todayMinutes = 0;
  let todayReviewed = 0;
  let todayCorrect = 0;
  const activeDays = new Set();

  for (const ev of events) {
    if (!ev || typeof ev !== "object") continue;
    const ts = Number.isFinite(Number(ev.timestampMs)) ? Number(ev.timestampMs) : nowMs;
    const dayStr = toIsoDay(ts);
    const mins = Math.max(0, Number(ev.durationMinutes) || 0);
    if (mins > 0 || (Number(ev.reviewedCount) || 0) > 0) {
      activeDays.add(dayStr);
    }
    if (dayStr === todayStr) {
      todayMinutes += mins;
      todayReviewed += Math.max(0, Number(ev.reviewedCount) || 0);
      todayCorrect += Math.max(0, Number(ev.correctCount) || 0);
    }
  }

  // Compute current consecutive streak ending today (or yesterday if not studied yet today)
  let streakDays = 0;
  let cursor = new Date(`${todayStr}T00:00:00.000Z`).getTime();
  if (!activeDays.has(toIsoDay(cursor))) {
    cursor -= MS_PER_DAY;
  }
  while (activeDays.has(toIsoDay(cursor))) {
    streakDays++;
    cursor -= MS_PER_DAY;
  }

  const accuracyPct = todayReviewed > 0 ? Math.round((todayCorrect / todayReviewed) * 100) : 0;
  const goalProgressPct = Math.min(100, Math.round((todayMinutes / goal) * 100));

  return {
    date: todayStr,
    todayMinutes: Number(todayMinutes.toFixed(1)),
    dailyGoalMinutes: goal,
    goalMet: todayMinutes >= goal,
    goalProgressPct,
    todayReviewed,
    todayCorrect,
    accuracyPct,
    streakDays,
  };
}
