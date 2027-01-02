/**
 * Stages 59 & 63 — Pure Offline Practical Russian Tools
 * - Stage 59: Russian typing practice scorer (accuracy, WPM/CPM, mismatched positions, ё/е note)
 * - Stage 63: Local-only bilingual SRT subtitle parser & timestamp aligner
 * Zero external dependencies, zero network uploads.
 */

const STRESS_MARK_RE = /\u0301/g;

function stripStress(s) {
  return String(s || "").replace(STRESS_MARK_RE, "");
}

/**
 * Stage 59: Score a Russian typing practice session.
 */
export function scoreTypingPractice(targetText, typedText, elapsedMs = 60_000) {
  const target = stripStress(String(targetText || "")).trim();
  const typed = stripStress(String(typedText || ""));
  const targetChars = [...target];
  const typedChars = [...typed];
  const compareLen = Math.max(targetChars.length, typedChars.length, 1);

  let correctChars = 0;
  let yoSoftMismatches = 0;
  const errors = [];

  for (let i = 0; i < compareLen; i++) {
    const exp = targetChars[i] ?? null;
    const act = typedChars[i] ?? null;
    if (exp === act && exp !== null) {
      correctChars++;
    } else if (
      exp !== null &&
      act !== null &&
      exp.toLowerCase() === "ё" &&
      act.toLowerCase() === "е"
    ) {
      yoSoftMismatches++;
      errors.push({ index: i, expected: exp, actual: act, kind: "yo_vs_e" });
    } else {
      errors.push({
        index: i,
        expected: exp,
        actual: act,
        kind: exp === null ? "extra" : act === null ? "missing" : "mismatch",
      });
    }
  }

  const minutes = Math.max(1 / 60, Number(elapsedMs) / 60_000);
  const cpm = Math.round(typedChars.length / minutes);
  const wpm = Math.round((typedChars.length / 5) / minutes);
  const accuracyPct = targetChars.length === 0 ? 100 : Math.round((correctChars / compareLen) * 100);

  return {
    accuracyPct,
    cpm,
    wpm,
    correctChars,
    totalTargetChars: targetChars.length,
    yoSoftMismatches,
    completed: typed.trim() === target,
    errors,
  };
}

function parseSrtTimestamp(ts) {
  const m = /(\d{2}):(\d{2}):(\d{2})[,.](\d{3})/.exec(String(ts || "").trim());
  if (!m) return null;
  return Number(m[1]) * 3600_000 + Number(m[2]) * 60_000 + Number(m[3]) * 1000 + Number(m[4]);
}

/**
 * Parse raw SRT/VTT cue blocks into structured timestamped cues.
 */
export function parseSrtCues(rawText) {
  const text = String(rawText || "").replace(/\r\n/g, "\n").replace(/^WEBVTT\s*/i, "").trim();
  if (!text) return [];
  const blocks = text.split(/\n{2,}/);
  const cues = [];
  for (const block of blocks) {
    const lines = block.split("\n").map((l) => l.trim()).filter(Boolean);
    if (lines.length < 2) continue;
    const tsLineIdx = lines.findIndex((l) => l.includes("-->"));
    if (tsLineIdx === -1) continue;
    const [startRaw, endRaw] = lines[tsLineIdx].split("-->").map((p) => p.trim());
    const startMs = parseSrtTimestamp(startRaw);
    const endMs = parseSrtTimestamp(endRaw);
    if (startMs === null || endMs === null) continue;
    const body = lines.slice(tsLineIdx + 1).join(" ").trim();
    if (!body) continue;
    cues.push({
      index: cues.length + 1,
      startMs,
      endMs,
      text: body,
    });
  }
  return cues;
}

/**
 * Stage 63: Align primary (Russian) and secondary (Chinese) SRT subtitles locally by timestamp overlap.
 */
export function alignBilingualSubtitles(ruSrt, zhSrt, toleranceMs = 1500) {
  const ruCues = parseSrtCues(ruSrt);
  const zhCues = parseSrtCues(zhSrt);
  const tol = Math.max(0, Number(toleranceMs) || 1500);

  return ruCues.map((ru) => {
    const overlapping = zhCues.filter(
      (zh) => zh.endMs >= ru.startMs - tol && zh.startMs <= ru.endMs + tol
    );
    return {
      index: ru.index,
      startMs: ru.startMs,
      endMs: ru.endMs,
      ruText: ru.text,
      zhText: overlapping.map((z) => z.text).join(" "),
      matchedCount: overlapping.length,
    };
  });
}
