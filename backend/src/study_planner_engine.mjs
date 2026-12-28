/**
 * D05 / E02 / F07 — Synonym Contrast Cards, Daily Study Plan Scheduler & Exam Set Builder.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

export const SYNONYM_CONTRAST_CARDS = Object.freeze([
  Object.freeze({
    id: "syn-znat-umet",
    pair: ["зна́ть", "уме́ть"],
    contrast: "зна́ть 表示「知道/认识（信息或人）」，уме́ть 表示「会/掌握（技能）」。",
    examples: [
      { ru: "зна́ть отве́т", zh: "知道答案" },
      { ru: "уме́ть пла́вать", zh: "会游泳" },
    ],
  }),
  Object.freeze({
    id: "syn-znat-person",
    pair: ["зна́ть кого́"],
    contrast: "зна́ть 后接第四格（宾格）可表示「认识某人」。",
    examples: [
      { ru: "зна́ть А́нну", zh: "认识安娜" },
    ],
  }),
  Object.freeze({
    id: "syn-smotret-videt",
    pair: ["смотре́ть", "ви́деть"],
    contrast: "смотре́ть 强调主动观看/观察，ви́деть 强调视觉感知结果（看见）。",
    examples: [
      { ru: "смотре́ть фильм", zh: "看电影（主动）" },
      { ru: "ви́деть дом", zh: "看见房子（感知）" },
    ],
  }),
  Object.freeze({
    id: "syn-slushat-slyshat",
    pair: ["слу́шать", "слы́шать"],
    contrast: "слу́шать 强调主动倾听，слы́шать 强调听觉感知结果（听见）。",
    examples: [
      { ru: "слу́шать му́зыку", zh: "听音乐（主动）" },
      { ru: "слы́шать шум", zh: "听见噪音（感知）" },
    ],
  }),
  Object.freeze({
    id: "syn-govorit-skazat",
    pair: ["говори́ть", "сказа́ть"],
    contrast: "говори́ть（未完成体）强调说话过程或习惯，сказа́ть（完成体）强调一次具体发言。",
    examples: [
      { ru: "говори́ть ме́дленно", zh: "慢慢地说（过程）" },
      { ru: "сказа́ть пра́вду", zh: "说出真相（一次）" },
    ],
  }),
]);

const STUDY_GOALS = new Set(["travel", "exam", "business", "daily", "study_abroad"]);

/**
 * E02-01..05: Build a 7-day study schedule prioritizing due reviews within strict daily budget.
 */
export function buildDailyStudyPlan({
  goal = "daily",
  dailyMinutes,
  activeWeekdays = [1, 2, 3, 4, 5, 6, 7],
  dueReviewCount = 0,
  minutesPerReview = 1,
  startIsoDate = "2026-12-28",
} = {}) {
  const errors = [];
  const normGoal = String(goal || "").trim().toLowerCase();
  if (!STUDY_GOALS.has(normGoal)) errors.push("invalid_goal");

  if (dailyMinutes === null || dailyMinutes === undefined || String(dailyMinutes).trim() === "") {
    errors.push("missing_daily_minutes");
  }
  const mins = Number(dailyMinutes);
  if (!Number.isFinite(mins) || mins <= 0 || mins > 480) {
    errors.push("invalid_daily_minutes");
  }
  const validDays = new Set(
    (activeWeekdays || []).map((d) => Number(d)).filter((d) => Number.isInteger(d) && d >= 1 && d <= 7)
  );
  if (validDays.size === 0) errors.push("no_active_weekdays");
  if (errors.length > 0) return { ok: false, errors, days: [] };

  const startMs = Date.parse(`${startIsoDate}T00:00:00Z`);
  let remainingDue = Math.max(0, Math.floor(Number(dueReviewCount) || 0));
  const mpr = Math.max(0.5, Number(minutesPerReview) || 1);
  const days = [];

  for (let i = 0; i < 7; i++) {
    const dt = new Date(startMs + i * 86400000);
    const jsDay = dt.getUTCDay(); // 0=Sun..6=Sat
    const isoWeekday = jsDay === 0 ? 7 : jsDay; // 1=Mon..7=Sun
    const date = dt.toISOString().slice(0, 10);
    if (!validDays.has(isoWeekday)) {
      days.push({ date, isoWeekday, active: false, reviewMinutes: 0, newWordMinutes: 0, listeningMinutes: 0, remainingMinutes: 0 });
      continue;
    }
    const maxReviewsToday = Math.floor(mins / mpr);
    const assignedReviews = Math.min(remainingDue, maxReviewsToday);
    const reviewMinutes = Math.min(mins, Math.ceil(assignedReviews * mpr));
    remainingDue -= assignedReviews;

    const leftover = Math.max(0, mins - reviewMinutes);
    const newWordMinutes = normGoal === "exam" ? Math.round(leftover * 0.65) : Math.round(leftover * 0.5);
    const listeningMinutes = leftover - newWordMinutes;

    days.push({
      date,
      isoWeekday,
      active: true,
      assignedReviews,
      reviewMinutes,
      newWordMinutes,
      listeningMinutes,
      remainingMinutes: leftover,
    });
  }

  return { ok: true, goal: normGoal, dailyMinutes: mins, unscheduledDueReviews: remainingDue, days };
}

/**
 * F07-02..05: Filter unique exam questions by skills/topics/levels without duplicate padding.
 */
export function buildExamPracticeSet(questions = [], {
  skills = null,
  topics = null,
  levels = null,
  requestedCount = 10,
  mode = "explain",
} = {}) {
  const skillSet = Array.isArray(skills) && skills.length > 0 ? new Set(skills.map((s) => String(s).toLowerCase())) : null;
  const topicSet = Array.isArray(topics) && topics.length > 0 ? new Set(topics.map((t) => String(t).toLowerCase())) : null;
  const levelSet = Array.isArray(levels) && levels.length > 0 ? new Set(levels.map((l) => String(l).toUpperCase())) : null;

  const seen = new Set();
  const matched = [];
  for (const q of questions || []) {
    if (!q || !q.id) continue;
    const id = String(q.id).trim();
    if (seen.has(id)) continue;
    if (skillSet && !skillSet.has(String(q.skill || "").toLowerCase())) continue;
    if (topicSet && !topicSet.has(String(q.topic || "").toLowerCase())) continue;
    if (levelSet && !levelSet.has(String(q.level || "").toUpperCase())) continue;
    seen.add(id);
    matched.push(q);
  }

  const req = Math.max(1, Math.floor(Number(requestedCount) || 1));
  const selected = matched.slice(0, req);
  const safeMode = mode === "timed" ? "timed" : "explain";

  return {
    matchedCount: matched.length,
    requestedCount: req,
    selectedCount: selected.length,
    shortfall: Math.max(0, req - selected.length),
    mode: safeMode,
    timeLimitMinutes: safeMode === "timed" ? Math.max(1, Math.ceil(selected.length * 1.5)) : null,
    items: selected,
  };
}
