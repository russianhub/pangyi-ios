/**
 * Batch-700 (E01–E08 & F01–F08) — Study-Loop Cursor Editor, Sense-Merged Due Queue,
 * Listening Resume Pointer, Reading Progress Tracker & Mock Exam Grader.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

/**
 * E06: Insert letter at cursor replacing selected range cleanly (preserves adjacent chars & accents).
 */
export function insertAtCursorSelection(text = "", { start = 0, end = 0, insert = "" } = {}) {
  const s = String(text || "");
  const a = Math.max(0, Math.min(s.length, Math.floor(Number(start) || 0)));
  const b = Math.max(a, Math.min(s.length, Math.floor(Number(end) || a)));
  const next = s.slice(0, a) + String(insert || "") + s.slice(b);
  return { text: next, cursor: a + String(insert || "").length };
}

/**
 * E04: Merge due review cards referencing the same senseId across multiple wordbooks (earliest due wins).
 */
export function mergeDueReviewsAcrossWordbooks(cards = []) {
  const bySense = new Map();
  for (const c of cards || []) {
    if (!c || !c.senseId) continue;
    const id = String(c.senseId).trim();
    const dueMs = Number(c.dueAtMs) || 0;
    const prev = bySense.get(id);
    if (!prev || dueMs < prev.dueAtMs) {
      bySense.set(id, {
        ...c,
        senseId: id,
        dueAtMs: dueMs,
        sourceBooks: Array.from(new Set([...(prev?.sourceBooks || []), ...(c.bookId ? [c.bookId] : [])])),
      });
    } else if (c.bookId) {
      prev.sourceBooks = Array.from(new Set([...prev.sourceBooks, c.bookId]));
    }
  }
  return Array.from(bySense.values()).sort((a, b) => a.dueAtMs - b.dueAtMs);
}

/**
 * E08 / F02: Clamp playback speed to supported presets (0.75x / 1.0x / 1.25x) and track resume line index.
 */
export function createAudioPlaybackState({ totalLines = 1, initialLine = 0, speed = 1.0 } = {}) {
  const presets = [0.75, 1.0, 1.25];
  const clampLine = (i) => Math.max(0, Math.min(Math.max(0, totalLines - 1), Math.floor(Number(i) || 0)));
  const nearestSpeed = (v) => presets.reduce((best, cur) => (Math.abs(cur - v) < Math.abs(best - v) ? cur : best), 1.0);
  return {
    totalLines: Math.max(1, Math.floor(Number(totalLines) || 1)),
    currentLine: clampLine(initialLine),
    speed: nearestSpeed(Number(speed) || 1.0),
  };
}

/**
 * F06 / F07: Grade a mock exam submission with per-skill accuracy breakdown & pass threshold (66%).
 */
export function gradeMockExamSubmission(questions = [], answersById = {}, { passPct = 66 } = {}) {
  const bySkill = new Map();
  let total = 0;
  let correct = 0;
  const wrongIds = [];

  for (const q of questions || []) {
    if (!q || !q.id) continue;
    total++;
    const skill = String(q.skill || "general");
    if (!bySkill.has(skill)) bySkill.set(skill, { total: 0, correct: 0 });
    const st = bySkill.get(skill);
    st.total++;
    const userAns = answersById[q.id];
    if (userAns !== undefined && String(userAns) === String(q.answer)) {
      correct++;
      st.correct++;
    } else {
      wrongIds.push(q.id);
    }
  }
  const scorePct = total === 0 ? 0 : Number(((correct / total) * 100).toFixed(1));
  const skillBreakdown = Object.fromEntries(
    Array.from(bySkill.entries()).map(([k, v]) => [
      k,
      { ...v, pct: v.total === 0 ? 0 : Number(((v.correct / v.total) * 100).toFixed(1)) },
    ])
  );
  return {
    total,
    correct,
    scorePct,
    passed: scorePct >= passPct,
    wrongIds,
    skillBreakdown,
  };
}
