/**
 * Stage 46 — Offline Russian Placement Diagnostic & Personalized Path Engine
 * Pure, zero-dependency module (works in Node.js, Cloudflare Workers, or bundled JS).
 * Zero cloud cost: runs entirely locally with no user text sent to any server.
 */

export function estimateCefrLevel(weightedRatio) {
  if (weightedRatio >= 0.85) return "B2";
  if (weightedRatio >= 0.65) return "B1";
  if (weightedRatio >= 0.45) return "A2";
  if (weightedRatio >= 0.20) return "A1";
  return "A0";
}

export function evaluatePlacementDiagnostic(answers = {}, pack) {
  if (!pack || !Array.isArray(pack.questions) || !Array.isArray(pack.domains)) {
    throw new Error("invalid_diagnostic_pack");
  }

  const domainMap = new Map(pack.domains.map((d) => [d.id, d]));
  const stats = new Map();
  for (const d of pack.domains) {
    stats.set(d.id, {
      domain: d.id,
      titleZh: d.titleZh,
      targetModule: d.targetModule,
      correct: 0,
      total: 0,
      weightedCorrect: 0,
      weightedTotal: 0,
    });
  }

  let totalCorrect = 0;
  let totalQuestions = pack.questions.length;
  let weightedCorrect = 0;
  let weightedTotal = 0;
  let answeredCount = 0;
  const wrongItems = [];

  for (const q of pack.questions) {
    const w = Number.isFinite(Number(q.weight)) && Number(q.weight) > 0 ? Number(q.weight) : 1;
    weightedTotal += w;
    const dStat = stats.get(q.domain);
    if (dStat) {
      dStat.total += 1;
      dStat.weightedTotal += w;
    }

    const userAns = answers && Object.prototype.hasOwnProperty.call(answers, q.id)
      ? answers[q.id]
      : undefined;
    const isAnswered = Number.isInteger(userAns) && userAns >= 0 && userAns < q.options.length;
    if (isAnswered) answeredCount += 1;

    const isCorrect = isAnswered && userAns === q.correctIndex;
    if (isCorrect) {
      totalCorrect += 1;
      weightedCorrect += w;
      if (dStat) {
        dStat.correct += 1;
        dStat.weightedCorrect += w;
      }
    } else {
      wrongItems.push({
        id: q.id,
        domain: q.domain,
        level: q.level,
        correctIndex: q.correctIndex,
        userAnswer: isAnswered ? userAns : null,
        explanationZh: q.explanationZh,
      });
    }
  }

  const weightedRatio = weightedTotal > 0 ? weightedCorrect / weightedTotal : 0;
  const level = estimateCefrLevel(weightedRatio);

  const domainBreakdown = Array.from(stats.values()).map((d) => ({
    ...d,
    accuracy: d.total > 0 ? Number((d.correct / d.total).toFixed(2)) : 0,
    weightedRatio: d.weightedTotal > 0 ? Number((d.weightedCorrect / d.weightedTotal).toFixed(2)) : 0,
  }));

  // Weakest domains first
  const rankedWeak = [...domainBreakdown].sort(
    (a, b) => a.weightedRatio - b.weightedRatio || a.accuracy - b.accuracy
  );

  const recommendedPlan = rankedWeak.slice(0, 3).map((d, idx) => ({
    priority: idx + 1,
    domain: d.domain,
    titleZh: d.titleZh,
    targetModule: d.targetModule,
    dailyMinutes: idx === 0 ? 15 : 10,
    reasonZh:
      d.accuracy < 0.5
        ? `当前正确率 ${Math.round(d.accuracy * 100)}%，建议优先巩固基础规则`
        : d.accuracy < 1
          ? `当前正确率 ${Math.round(d.accuracy * 100)}%，适合进阶专项训练`
          : "已全部答对，可保持每周一次快速复盘",
  }));

  return {
    level,
    answeredCount,
    totalCorrect,
    totalQuestions,
    weightedScore: weightedCorrect,
    weightedMax: weightedTotal,
    weightedRatio: Number(weightedRatio.toFixed(4)),
    domainBreakdown,
    weakestDomain: rankedWeak[0] ? domainMap.get(rankedWeak[0].domain)?.id || rankedWeak[0].domain : null,
    recommendedPlan,
    wrongItems,
  };
}
