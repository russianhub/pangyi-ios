/**
 * E07 / F08 — Vocabulary Game Engine & Weekly Study Report Aggregator.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

/**
 * E07: Build a matching-game round with unique word IDs and unique glosses (no ambiguous duplicates).
 */
export function buildVocabMatchRound(words = [], { pairCount = 6 } = {}) {
  const seenIds = new Set();
  const seenGloss = new Set();
  const pool = [];
  for (const w of words || []) {
    if (!w || !w.id) continue;
    const id = String(w.id).trim();
    const ru = String(w.ru || w.word || "").trim();
    const zh = String(w.zh || w.gloss || "").trim();
    if (!id || !ru || !zh) continue;
    if (seenIds.has(id) || seenGloss.has(zh)) continue;
    seenIds.add(id);
    seenGloss.add(zh);
    pool.push({ id, ru, zh });
  }
  const req = Math.max(1, Math.floor(Number(pairCount) || 6));
  const selected = pool.slice(0, req);
  return {
    requestedCount: req,
    selectedCount: selected.length,
    shortfall: Math.max(0, req - selected.length),
    pairs: selected,
  };
}

/**
 * E07: Score a vocabulary game session and return missed IDs for mistake-book handoff.
 */
export function scoreVocabGameSession(answers = []) {
  let correct = 0;
  let streak = 0;
  let maxStreak = 0;
  const missedIds = [];

  for (const a of answers || []) {
    if (!a || !a.id) continue;
    if (a.isCorrect === true) {
      correct++;
      streak++;
      if (streak > maxStreak) maxStreak = streak;
    } else {
      streak = 0;
      missedIds.push(String(a.id));
    }
  }
  const total = (answers || []).filter((a) => a && a.id).length;
  const accuracy = total === 0 ? 0 : Number(((correct / total) * 100).toFixed(1));
  return {
    total,
    correct,
    wrong: total - correct,
    accuracy,
    maxStreak,
    missedIds: Array.from(new Set(missedIds)),
  };
}

/**
 * F08: Aggregate weekly study logs with weighted accuracy (never naive average of percentages).
 */
export function buildWeeklyStudyReport(dailyLogs = []) {
  let activeDays = 0;
  let totalMinutes = 0;
  let totalReviews = 0;
  let totalNewWords = 0;
  let totalAttempts = 0;
  let totalCorrect = 0;
  let curStreak = 0;
  let bestStreak = 0;
  const domainErrors = new Map();

  const sorted = [...(dailyLogs || [])]
    .filter((d) => d && d.date)
    .sort((a, b) => String(a.date).localeCompare(String(b.date)));

  for (const d of sorted) {
    const mins = Math.max(0, Number(d.minutes) || 0);
    const reviews = Math.max(0, Math.floor(Number(d.reviews) || 0));
    const newWords = Math.max(0, Math.floor(Number(d.newWords) || 0));
    const attempts = Math.max(0, Math.floor(Number(d.attempts) || 0));
    const correct = Math.min(attempts, Math.max(0, Math.floor(Number(d.correct) || 0)));

    totalMinutes += mins;
    totalReviews += reviews;
    totalNewWords += newWords;
    totalAttempts += attempts;
    totalCorrect += correct;

    if (mins > 0 || reviews > 0 || newWords > 0) {
      activeDays++;
      curStreak++;
      if (curStreak > bestStreak) bestStreak = curStreak;
    } else {
      curStreak = 0;
    }

    if (d.errorsByDomain && typeof d.errorsByDomain === "object") {
      for (const [dom, cnt] of Object.entries(d.errorsByDomain)) {
        const n = Math.max(0, Math.floor(Number(cnt) || 0));
        if (n > 0) domainErrors.set(dom, (domainErrors.get(dom) || 0) + n);
      }
    }
  }

  const weakDomains = Array.from(domainErrors.entries())
    .map(([domain, errorCount]) => ({ domain, errorCount }))
    .sort((a, b) => b.errorCount - a.errorCount || a.domain.localeCompare(b.domain));

  return {
    dayCount: sorted.length,
    activeDays,
    totalMinutes,
    totalReviews,
    totalNewWords,
    totalAttempts,
    totalCorrect,
    weightedAccuracy: totalAttempts === 0 ? 0 : Number(((totalCorrect / totalAttempts) * 100).toFixed(1)),
    bestStreak,
    weakDomains,
  };
}
