/**
 * Round 2 Batch E & F Engine: Mastery Scoring, Confidence Calibration,
 * Streak Freeze Tolerance, Shadowing Rhythm & Essay Annotation.
 */

export function calibrateDiagnosticConfidence(answers = [], totalExpected = 20) {
  const answered = answers.filter((a) => a !== null && a !== undefined).length;
  const ratio = totalExpected > 0 ? Math.min(1, answered / totalExpected) : 0;
  const level = ratio >= 0.85 ? 'high' : ratio >= 0.5 ? 'medium' : 'low';
  return { answered, totalExpected, completionRatio: Math.round(ratio * 100) / 100, confidence: level };
}

export function clusterWeakTopics(mistakes = []) {
  const map = new Map();
  for (const m of mistakes) {
    const key = m.topic || 'unknown';
    map.set(key, (map.get(key) || 0) + (m.weight ?? 1));
  }
  return [...map.entries()]
    .map(([topic, score]) => ({ topic, score }))
    .sort((a, b) => b.score - a.score);
}

export function evaluateStreakWithFreeze({ activeDays = [], freezeTokens = 0 }) {
  const sorted = [...new Set(activeDays)].sort();
  if (sorted.length === 0) return { streak: 0, freezesUsed: 0 };
  let streak = 1;
  let freezesUsed = 0;
  let remaining = Math.max(0, Number(freezeTokens));
  for (let i = sorted.length - 1; i > 0; i -= 1) {
    const diffDays = Math.round((Date.parse(sorted[i]) - Date.parse(sorted[i - 1])) / 86400_000);
    if (diffDays === 1) {
      streak += 1;
    } else if (diffDays === 2 && remaining > 0) {
      remaining -= 1;
      freezesUsed += 1;
      streak += 1;
    } else {
      break;
    }
  }
  return { streak, freezesUsed };
}

export function scoreShadowingRhythm({ targetDurationMs, actualDurationMs }) {
  const target = Math.max(1, Number(targetDurationMs));
  const actual = Math.max(1, Number(actualDurationMs));
  const ratio = actual / target;
  const deviation = Math.abs(1 - ratio);
  const paceLabel = ratio < 0.8 ? 'too_fast' : ratio > 1.25 ? 'too_slow' : 'good';
  const score = Math.max(0, Math.round((1 - Math.min(1, deviation)) * 100));
  return { ratio: Math.round(ratio * 100) / 100, paceLabel, score };
}

export function annotateRussianEssayErrors(text = '') {
  const s = String(text);
  const annotations = [];
  if (/[а-яё][a-z]|[a-z][а-яё]/i.test(s)) {
    annotations.push({ code: 'MIXED_SCRIPT', messageZh: '检测到西里尔与拉丁字母混写，请核对拼写' });
  }
  if (/\s+,/.test(s)) {
    annotations.push({ code: 'SPACE_BEFORE_COMMA', messageZh: '俄语逗号前不应留空格' });
  }
  if (/жи|ши/.test(s) && /(?:жы|шы)/i.test(s)) {
    annotations.push({ code: 'ORTHO_ZHY_SHY', messageZh: '拼写规则：жи/ши 永远写 и 不写 ы' });
  } else if (/(?:жы|шы|ча|ща)/i.test(s) && /(?:жы|шы|чя|щя)/i.test(s)) {
    annotations.push({ code: 'ORTHO_VOWEL', messageZh: '请检查 жи/ши/ча/ща 正字法规则' });
  }
  if (!/,\s*что(?=\s|$|[.,!?])/i.test(s) && /(?:^|\s)знаю\s+что(?=\s|$|[.,!?])/i.test(s)) {
    annotations.push({ code: 'MISSING_COMMA_CHTO', messageZh: '从句连词 что 前通常需要逗号' });
  }
  return { issueCount: annotations.length, annotations };
}

export function computeWeightedMasteryScore({ accuracy = 0, speedFactor = 1, retentionRate = 0 }) {
  const a = Math.max(0, Math.min(1, Number(accuracy)));
  const sp = Math.max(0.5, Math.min(1, Number(speedFactor)));
  const r = Math.max(0, Math.min(1, Number(retentionRate)));
  const score = Math.round((a * 0.45 + r * 0.4 + sp * 0.15) * 100);
  return { score, mastered: score >= 80 };
}
