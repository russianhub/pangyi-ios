/**
 * B02 / B03 / B07 / F08 / G04 / G05 — Keyboard Layout Fixer, Undoable Translate Buffer,
 * Overlapping Study-Interval Merger, Price Direction Parser & Bilingual Checklist Builder.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

const QWERTY_TO_RU = {
  q: "й", w: "ц", e: "у", r: "к", t: "е", y: "н", u: "г", i: "ш", o: "щ", p: "з", "[": "х", "]": "ъ",
  a: "ф", s: "ы", d: "в", f: "а", g: "п", h: "р", j: "о", k: "л", l: "д", ";": "ж", "'": "э",
  z: "я", x: "ч", c: "с", v: "м", b: "и", n: "т", m: "ь", ",": "б", ".": "ю", "`": "ё",
};

/**
 * B02: Suggest Russian ЙЦУКЕН candidate when user typed Latin QWERTY by mistake (e.g. "ghbdtn" -> "привет").
 */
export function suggestRussianFromWrongLayout(input = "") {
  const s = String(input || "").trim();
  if (!s || /[\u0400-\u04ff]/.test(s)) return null;
  let mapped = "";
  for (const ch of s) {
    const lower = ch.toLowerCase();
    const ru = QWERTY_TO_RU[lower];
    if (!ru) {
      mapped += ch;
    } else {
      mapped += ch !== lower ? ru.toUpperCase() : ru;
    }
  }
  return mapped === s ? null : { original: s, suggestedRu: mapped };
}

/**
 * B03: Validate translate input scalar limit (300) and manage short-lived undo buffer after clear.
 */
export function createTranslateInputController({ maxScalars = 300, undoWindowMs = 10_000 } = {}) {
  let text = "";
  let lastCleared = null;

  return {
    setText(next) {
      const val = String(next || "");
      const scalars = Array.from(val).length;
      text = val;
      return {
        scalarCount: scalars,
        overLimit: scalars > maxScalars,
        suggestion: scalars > maxScalars ? "超出单次 300 字符上限，建议选段翻译或使用文档翻译。" : "",
      };
    },
    clear(nowMs = Date.now()) {
      if (text) lastCleared = { text, clearedAtMs: nowMs };
      text = "";
    },
    undoClear(nowMs = Date.now()) {
      if (!lastCleared) return { restored: false, text };
      if (nowMs - lastCleared.clearedAtMs > undoWindowMs) {
        lastCleared = null;
        return { restored: false, reason: "undo_window_expired", text };
      }
      text = lastCleared.text;
      lastCleared = null;
      return { restored: true, text };
    },
    getText() {
      return text;
    },
  };
}

/**
 * B07: Default voice-rate reset & client diagnostic summary (no PII).
 */
export function buildDiagnosticInfo({ appVersion = "", apiVersion = "v1", incidentId = "", speechRate = 1.0 } = {}) {
  const clampedRate = Math.min(2.0, Math.max(0.5, Number(speechRate) || 1.0));
  return {
    appVersion: String(appVersion || "unknown"),
    apiVersion: String(apiVersion || "v1"),
    incidentId: String(incidentId || "none"),
    speechRate: clampedRate,
    defaultSpeechRate: 1.0,
  };
}

/**
 * F08: Merge overlapping cross-device study intervals [startMs, endMs] so durations never double-count.
 */
export function mergeOverlappingStudyIntervals(intervals = []) {
  const valid = (intervals || [])
    .filter((iv) => iv && Number.isFinite(iv.startMs) && Number.isFinite(iv.endMs) && iv.endMs > iv.startMs)
    .sort((a, b) => a.startMs - b.startMs);
  if (valid.length === 0) return { merged: [], totalMinutes: 0 };

  const merged = [{ startMs: valid[0].startMs, endMs: valid[0].endMs }];
  for (let i = 1; i < valid.length; i++) {
    const cur = valid[i];
    const last = merged[merged.length - 1];
    if (cur.startMs <= last.endMs) {
      last.endMs = Math.max(last.endMs, cur.endMs);
    } else {
      merged.push({ startMs: cur.startMs, endMs: cur.endMs });
    }
  }
  const totalMs = merged.reduce((acc, iv) => acc + (iv.endMs - iv.startMs), 0);
  return { merged, totalMinutes: Number((totalMs / 60000).toFixed(2)) };
}

/**
 * G04: Distinguish "降到 X" (target price = X) vs "降低 X" (delta = -X), plus MOQ vs order qty check.
 */
export function evaluateNegotiationPriceMove({ currentPrice, phrase = "", moq = 0, orderQty = 0 } = {}) {
  const base = Number(currentPrice);
  if (!Number.isFinite(base) || base <= 0) return { ok: false, error: "invalid_current_price" };
  const s = String(phrase || "").trim();
  const toMatch = /(?:降到|降至|调至)\s*(\d+(?:\.\d+)?)/.exec(s);
  const byMatch = /(?:降低|降价|减少|下调)\s*(\d+(?:\.\d+)?)/.exec(s);

  let mode = "unknown";
  let newPrice = base;
  let delta = 0;
  if (toMatch) {
    mode = "target_price";
    newPrice = Number(toMatch[1]);
    delta = Number((newPrice - base).toFixed(2));
  } else if (byMatch) {
    mode = "price_reduction";
    const drop = Number(byMatch[1]);
    newPrice = Number((base - drop).toFixed(2));
    delta = Number((-drop).toFixed(2));
  }
  return {
    ok: mode !== "unknown" && newPrice >= 0,
    mode,
    currentPrice: base,
    newPrice,
    delta,
    moq: Math.max(0, Number(moq) || 0),
    orderQty: Math.max(0, Number(orderQty) || 0),
    meetsMoq: Number(orderQty) >= Number(moq),
  };
}

/**
 * G05: Split study-abroad document requirements into checkable bilingual todo items preserving campus/room info.
 */
export function buildCampusChecklist(items = [], location = {}) {
  return {
    location: {
      campus: String(location.campus || "").trim(),
      building: String(location.building || "").trim(),
      room: String(location.room || "").trim(),
    },
    todos: (items || [])
      .filter((it) => it && (it.zh || it.ru))
      .map((it, idx) => ({
        id: it.id || `todo-${idx + 1}`,
        zh: String(it.zh || "").trim(),
        ru: String(it.ru || "").trim(),
        checked: it.checked === true,
      })),
  };
}
