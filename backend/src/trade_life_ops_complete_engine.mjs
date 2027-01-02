/**
 * Batch-800 Complete Engine (G01–G08, H01–H07, I01–I08)
 * Pure ESM, zero-dependency, zero-cloud-cost deterministic engines for
 * trade/life workflows, OCR/subtitle/terminology guards, and ops/entitlement safety.
 */

// --- Batch G: Trade, Negotiation, Life Services & Russian Address ---

export function stripEmailQuotedHistory(rawBody = '') {
  const lines = String(rawBody).split(/\r?\n/);
  const freshLines = [];
  let collapsedCount = 0;
  let inQuoted = false;
  for (const line of lines) {
    if (
      !inQuoted &&
      (/^>/.test(line.trim()) ||
        /^On .+ wrote:$/i.test(line.trim()) ||
        /^-{3,}\s*Original Message\s*-{3,}$/i.test(line.trim()))
    ) {
      inQuoted = true;
    }
    if (inQuoted) {
      collapsedCount += 1;
    } else {
      freshLines.push(line);
    }
  }
  return {
    latestBody: freshLines.join('\n').trim(),
    collapsedQuoteLines: collapsedCount,
  };
}

export function sanitizeCsvCell(value) {
  const str = String(value ?? '');
  return /^[=+\-@\t\r]/.test(str) ? `'${str}` : str;
}

export function buildQuotationLineItem({
  name,
  model = '',
  unit = 'pcs',
  quantity = 1,
  unitPrice = 0,
  taxIncluded = true,
  unclearAmount = false,
}) {
  if (unclearAmount) {
    return {
      name: sanitizeCsvCell(name),
      model: sanitizeCsvCell(model),
      unit,
      quantity,
      unitPrice: null,
      subtotal: null,
      status: 'NEEDS_VERIFICATION',
      taxPair: taxIncluded ? { zh: '含税', ru: 'с НДС' } : { zh: '不含税', ru: 'без НДС' },
    };
  }
  const qty = Number(quantity);
  const price = Number(unitPrice);
  const subtotal = Math.round(qty * price * 100) / 100;
  return {
    name: sanitizeCsvCell(name),
    model: sanitizeCsvCell(model),
    unit,
    quantity: qty,
    unitPrice: price,
    subtotal,
    status: 'OK',
    taxPair: taxIncluded ? { zh: '含税', ru: 'с НДС' } : { zh: '不含税', ru: 'без НДС' },
  };
}

export function trackNegotiationRounds(initialOffers = []) {
  const rounds = [];
  const recompute = () =>
    rounds.map((r, idx) => ({
      round: idx + 1,
      amount: r.amount,
      note: r.note,
      deltaFromPrev: idx === 0 ? 0 : Math.round((r.amount - rounds[idx - 1].amount) * 100) / 100,
    }));
  for (const o of initialOffers) {
    rounds.push({ amount: Number(o.amount), note: o.note || '' });
  }
  return {
    addOffer(amount, note = '') {
      rounds.push({ amount: Number(amount), note });
      return recompute();
    },
    undoLast() {
      rounds.pop();
      return recompute();
    },
    snapshot: recompute,
  };
}

export function parseRussianServiceAndAddress(text = '') {
  const input = String(text);
  const windowMatch = input.match(/окно\s*№?\s*(\d+)/i);
  const cityMatch = input.match(/г\.\s*([А-ЯЁA-Z][а-яёa-z-]+(?:\s+[А-ЯЁA-Z][а-яёa-z-]+)?)/u);
  const exactSpelling = input;
  const looseSearchKey = input.toLowerCase().replace(/ё/g, 'е');
  return {
    windowZh: windowMatch ? `${windowMatch[1]}号服务窗口` : null,
    city: cityMatch ? cityMatch[1] : null,
    exactSpelling,
    looseSearchKey,
  };
}

// --- Batch H: OCR Menu Alignment, Subtitle Timeline & Terminology Priority ---

export function alignMenuRowsAndPrices(ocrBoxes = [], rowTolerancePx = 12) {
  const pricePattern = /(\d[\d\s]*(?:[.,]\d{1,2})?)\s*(?:₽|руб\.?|р\.)/i;
  const dishes = [];
  const prices = [];
  for (const b of ocrBoxes) {
    if (pricePattern.test(b.text)) {
      prices.push(b);
    } else {
      dishes.push(b);
    }
  }
  return dishes.map((dish) => {
    const matched = prices
      .filter((p) => p.x > dish.x && Math.abs(p.y - dish.y) <= rowTolerancePx)
      .sort((a, b) => a.x - b.x)[0];
    return {
      dish: dish.text.trim(),
      price: matched ? matched.text.trim() : null,
      boxId: dish.id,
    };
  });
}

export function validateSubtitleTimeline(cues = []) {
  const normalized = cues.map((c, idx) => {
    const startMs = Math.max(0, Number(c.startMs));
    const endMs = Math.max(startMs + 200, Number(c.endMs));
    return {
      id: c.id ?? idx + 1,
      startMs,
      endMs,
      clampedNegativeDuration: Number(c.endMs) < Number(c.startMs),
      text: c.text || '',
    };
  });
  normalized.sort((a, b) => a.startMs - b.startMs);
  const overlaps = [];
  for (let i = 1; i < normalized.length; i += 1) {
    const prev = normalized[i - 1];
    const curr = normalized[i];
    if (curr.startMs < prev.endMs) {
      overlaps.push({
        prevId: prev.id,
        currId: curr.id,
        overlapStartMs: curr.startMs,
        overlapEndMs: Math.min(prev.endMs, curr.endMs),
      });
    }
  }
  return { cues: normalized, overlaps };
}

export function resolveTerminologyConflict(term, projectGlossary = {}, baseGlossary = {}) {
  const key = String(term).trim().toLowerCase();
  const candidates = [];
  if (projectGlossary[key]) {
    candidates.push({ source: 'project', translation: projectGlossary[key] });
  }
  if (baseGlossary[key]) {
    candidates.push({ source: 'base', translation: baseGlossary[key] });
  }
  const hasConflict =
    candidates.length > 1 && candidates[0].translation !== candidates[1].translation;
  return {
    term,
    selected: candidates[0] || null,
    hasConflict,
    candidates,
  };
}

// --- Batch I: Entitlement Atomicity, Storage/Download Guard, Feedback & Rollout ---

export function executeAtomicRedemption({ code, usedCodes, grantEntitlement }) {
  if (usedCodes.has(code)) {
    return { ok: false, rolledBack: false, reason: 'ALREADY_REDEEMED' };
  }
  usedCodes.add(code);
  try {
    const granted = grantEntitlement(code);
    if (!granted) {
      usedCodes.delete(code);
      return { ok: false, rolledBack: true, reason: 'ENTITLEMENT_GRANT_FAILED' };
    }
    return { ok: true, rolledBack: false, reason: 'REDEEMED' };
  } catch (err) {
    usedCodes.delete(code);
    return { ok: false, rolledBack: true, reason: err.message || 'ENTITLEMENT_ERROR' };
  }
}

export function evaluateExpiredMembershipAccess(userState) {
  const isPro = Boolean(userState?.isPro && !userState?.expired);
  return {
    canUseProQuota: isPro,
    canReadOwnFavorites: true,
    canExportOwnFavorites: true,
  };
}

export function checkDownloadAndStorageGuard({
  requiredBytes,
  availableBytes,
  interrupted = false,
  safetyMarginRatio = 1.15,
}) {
  const neededWithMargin = Math.ceil(requiredBytes * safetyMarginRatio);
  const hasEnoughSpace = availableBytes >= neededWithMargin;
  return {
    allowed: hasEnoughSpace && !interrupted,
    neededBytes: neededWithMargin,
    shortfallBytes: hasEnoughSpace ? 0 : neededWithMargin - availableBytes,
    shouldCleanupPartialFiles: interrupted || !hasEnoughSpace,
  };
}

export function classifyFeedbackAndFailure({
  category,
  message = '',
  licenseExpiresAtIso = null,
  nowIso = '2026-12-28T00:00:00Z',
  errorKind = null,
}) {
  const allowedCategories = new Set(['功能', '内容', '账号', '付费']);
  const normalizedCategory = allowedCategories.has(category) ? category : '功能';
  const redactedMessage = String(message)
    .replace(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi, '[REDACTED_EMAIL]')
    .replace(/\b\+?\d[\d\s-]{7,15}\d\b/g, '[REDACTED_PHONE]');

  let licenseStatus = 'ACTIVE';
  if (licenseExpiresAtIso) {
    const exp = Date.parse(licenseExpiresAtIso);
    const now = Date.parse(nowIso);
    if (exp <= now) {
      licenseStatus = 'EXPIRED_BLOCK_DISTRIBUTION';
    } else if (exp - now <= 7 * 86400 * 1000) {
      licenseStatus = 'EXPIRING_SOON_WARN';
    }
  }

  const failureMap = {
    permission: '平台无权限',
    queue: '资源排队',
    code: '代码失败',
  };

  return {
    category: normalizedCategory,
    redactedMessage,
    licenseStatus,
    failureBucket: errorKind ? failureMap[errorKind] || '代码失败' : null,
  };
}
