/**
 * Round 2 Batch G, H & I Engine: Customs Checklist, Postal Validator,
 * Medical Emergency Phrases, Bilingual Subtitle Align, Rollout Bucketing & Store Audit.
 */

export function validateRussianPostalCode(code = '') {
  const clean = String(code).trim();
  const valid = /^\d{6}$/.test(clean);
  return { code: clean, valid, reason: valid ? null : 'RU_POSTAL_MUST_BE_6_DIGITS' };
}

export function buildCustomsChecklist(incoterm = 'CIF') {
  const term = String(incoterm).trim().toUpperCase();
  const docs = ['商业发票 (Commercial Invoice)', '装箱单 (Packing List)', '合同 (Contract)'];
  if (['CIF', 'FOB', 'CFR'].includes(term)) {
    docs.push('海运提单 (Bill of Lading)');
  }
  if (term === 'CIF') {
    docs.push('货运保险单 (Insurance Policy)');
  }
  if (term === 'DDP') {
    docs.push('目的国完税清关凭证 (Import Duty Receipt)');
  }
  return { incoterm: term, requiredDocuments: docs };
}

export const MEDICAL_EMERGENCY_PHRASES = [
  { id: 'med_1', zh: '请帮我叫救护车', ru: 'Пожа́луйста, вы́зовите ско́рую по́мощь.' },
  { id: 'med_2', zh: '我对青霉素过敏', ru: 'У меня́ аллерги́я на пеницилли́н.' },
  { id: 'med_3', zh: '这里疼', ru: 'У меня́ боли́т здесь.' },
  { id: 'med_4', zh: '我需要急诊医生', ru: 'Мне ну́жен дежу́рный врач.' },
];

export function verifyBilingualSubtitleAlignment(ruCues = [], zhCues = [], maxDriftMs = 300) {
  const mismatches = [];
  const count = Math.min(ruCues.length, zhCues.length);
  for (let i = 0; i < count; i += 1) {
    const drift = Math.abs(Number(ruCues[i].startMs) - Number(zhCues[i].startMs));
    if (drift > maxDriftMs) {
      mismatches.push({ index: i, driftMs: drift });
    }
  }
  return {
    aligned: mismatches.length === 0 && ruCues.length === zhCues.length,
    countDiff: ruCues.length - zhCues.length,
    mismatches,
  };
}

export function deterministicRolloutBucket(userId = '', salt = 'pangyi-r2') {
  const input = `${salt}:${userId}`;
  let hash = 2166136261;
  for (let i = 0; i < input.length; i += 1) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return Math.abs(hash) % 100;
}

export function isUserInRollout(userId, percentage = 0, salt = 'pangyi-r2') {
  const pct = Math.max(0, Math.min(100, Number(percentage)));
  if (pct === 0) return false;
  if (pct === 100) return true;
  return deterministicRolloutBucket(userId, salt) < pct;
}

export function validateAntiCheatRedeemRate({ attemptsInWindow = 0, maxAttempts = 5 }) {
  const blocked = attemptsInWindow >= maxAttempts;
  return { allowed: !blocked, retryRequired: blocked, remaining: Math.max(0, maxAttempts - attemptsInWindow) };
}

export function buildReleaseReadinessGate({ testsPassed, totalTests, hasUnencryptedSql = false, billingEnabled = false }) {
  const reasons = [];
  if (testsPassed < totalTests || totalTests === 0) reasons.push('TESTS_INCOMPLETE_OR_FAILED');
  if (hasUnencryptedSql) reasons.push('UNENCRYPTED_SQL_DETECTED');
  if (billingEnabled) reasons.push('BILLING_MUST_STAY_OFF');
  return { ready: reasons.length === 0, reasons };
}
