/**
 * Round 2 Batch A & B Engine: Security Hardening, Secret/Env Validation,
 * Offline Resilience, A11y Copy, Keyboard & Crash Recovery.
 */

export function validateEnvBindings(env = {}, requiredKeys = []) {
  const missing = [];
  const placeholders = [];
  for (const key of requiredKeys) {
    const val = env[key];
    if (val === undefined || val === null || String(val).trim() === '') {
      missing.push(key);
    } else if (/^(?:0{8}-0{4}|REPLACE_ME|TODO|CHANGEME|placeholder)/i.test(String(val).trim())) {
      placeholders.push(key);
    }
  }
  return { ok: missing.length === 0 && placeholders.length === 0, missing, placeholders };
}

export function verifySignedRequestWindow({ timestampMs, nowMs = Date.now(), maxSkewMs = 300_000, nonce, seenNonces }) {
  const skew = Math.abs(Number(nowMs) - Number(timestampMs));
  if (!Number.isFinite(skew) || skew > maxSkewMs) {
    return { ok: false, reason: 'TIMESTAMP_OUT_OF_WINDOW' };
  }
  if (!nonce || typeof nonce !== 'string' || nonce.length < 16) {
    return { ok: false, reason: 'INVALID_NONCE' };
  }
  if (seenNonces && seenNonces.has(nonce)) {
    return { ok: false, reason: 'NONCE_REPLAYED' };
  }
  if (seenNonces) seenNonces.add(nonce);
  return { ok: true, reason: null };
}

export function createCircuitBreaker({ failureThreshold = 3, cooldownMs = 30_000 } = {}) {
  let failures = 0;
  let openedAt = null;
  return {
    canPass(nowMs = Date.now()) {
      if (openedAt === null) return true;
      if (nowMs - openedAt >= cooldownMs) {
        openedAt = null;
        failures = 0;
        return true;
      }
      return false;
    },
    recordSuccess() {
      failures = 0;
      openedAt = null;
    },
    recordFailure(nowMs = Date.now()) {
      failures += 1;
      if (failures >= failureThreshold) openedAt = nowMs;
      return { failures, isOpen: openedAt !== null };
    },
  };
}

export function resolveOfflineFallbackState({ networkAvailable, hasLocalCache, cacheAgeMs = 0, maxStaleMs = 7 * 86400_000 }) {
  if (networkAvailable) return { source: 'network', staleWarning: false, canServe: true };
  if (hasLocalCache) {
    return {
      source: 'local_cache',
      staleWarning: cacheAgeMs > maxStaleMs,
      canServe: true,
    };
  }
  return { source: 'none', staleWarning: false, canServe: false };
}

export function computeDynamicFontScale({ basePt = 16, scaleFactor = 1.0, minPt = 12, maxPt = 32 }) {
  const scaled = Math.round(Number(basePt) * Number(scaleFactor) * 10) / 10;
  const clamped = Math.max(minPt, Math.min(maxPt, scaled));
  return { fontPt: clamped, expandToFullPage: clamped >= 24 };
}

export function buildA11yStatusAnnouncement({ status, errorCode = null, locale = 'zh' }) {
  if (status === 'error') {
    return locale === 'ru'
      ? `Ошибка выполнения${errorCode ? `: ${errorCode}` : ''}. Попробуйте снова.`
      : `操作失败${errorCode ? `（${errorCode}）` : ''}，请重试。`;
  }
  if (status === 'completed') {
    return locale === 'ru' ? 'Готово.' : '已完成。';
  }
  return locale === 'ru' ? 'Выполняется...' : '处理中…';
}

export function saveCrashRecoveryDraft(storageMap, key, draft) {
  if (!key || draft === undefined) return false;
  storageMap.set(key, { draft, savedAt: Date.now() });
  return true;
}

export function restoreCrashRecoveryDraft(storageMap, key, maxAgeMs = 86400_000, nowMs = Date.now()) {
  const rec = storageMap.get(key);
  if (!rec) return null;
  if (nowMs - rec.savedAt > maxAgeMs) {
    storageMap.delete(key);
    return null;
  }
  return rec.draft;
}
