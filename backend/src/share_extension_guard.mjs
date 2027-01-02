/**
 * H08 Share Extension & Widget Text Intake Guard (Pure ESM)
 * Enforces plain-text intake, no auto-fetch of shared URLs,
 * truncation reporting, and optional PII stripping before translation.
 */

const DEFAULT_MAX_CHARS = 300;
const URL_PATTERN = /\bhttps?:\/\/[^\s<>()]+/gi;

export function sanitizeSharedTextIntake(
  rawInput,
  { maxChars = DEFAULT_MAX_CHARS, redactPii = true } = {}
) {
  const input = typeof rawInput === 'string' ? rawInput : '';
  const trimmed = input.trim();

  if (!trimmed) {
    return {
      accepted: false,
      reason: 'EMPTY_SHARED_TEXT',
      displayText: '',
      detectedUrls: [],
      autoFetchBlocked: false,
      originalLength: 0,
      truncated: false,
      redactedCount: 0,
    };
  }

  const detectedUrls = [...new Set(trimmed.match(URL_PATTERN) || [])];
  const autoFetchBlocked = detectedUrls.length > 0;

  let working = trimmed;
  let redactedCount = 0;

  if (redactPii) {
    working = working.replace(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi, () => {
      redactedCount += 1;
      return '[REDACTED_EMAIL]';
    });
    working = working.replace(/\b\+?\d[\d\s-]{7,15}\d\b/g, () => {
      redactedCount += 1;
      return '[REDACTED_PHONE]';
    });
  }

  const codePoints = Array.from(working);
  const truncated = codePoints.length > maxChars;
  const displayText = truncated ? codePoints.slice(0, maxChars).join('') : working;

  return {
    accepted: true,
    reason: null,
    displayText,
    detectedUrls,
    autoFetchBlocked,
    originalLength: Array.from(trimmed).length,
    truncated,
    redactedCount,
  };
}
