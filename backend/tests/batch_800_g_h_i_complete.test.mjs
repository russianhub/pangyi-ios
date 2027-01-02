import test from 'node:test';
import assert from 'node:assert/strict';
import {
  stripEmailQuotedHistory,
  buildQuotationLineItem,
  trackNegotiationRounds,
  parseRussianServiceAndAddress,
  alignMenuRowsAndPrices,
  validateSubtitleTimeline,
  resolveTerminologyConflict,
  executeAtomicRedemption,
  evaluateExpiredMembershipAccess,
  checkDownloadAndStorageGuard,
  classifyFeedbackAndFailure,
} from '../src/trade_life_ops_complete_engine.mjs';

test('G01-G08: email quote fold, tax-paired quotation, negotiation undo & RU address/window parse', () => {
  const email = stripEmailQuotedHistory('你好，请查收最新报价。\nOn Mon, Ivan wrote:\n> old text\n> line2');
  assert.equal(email.latestBody, '你好，请查收最新报价。');
  assert.equal(email.collapsedQuoteLines, 3);

  const okItem = buildQuotationLineItem({
    name: '=CMD|calc',
    model: 'X-100',
    quantity: 10,
    unitPrice: 125.5,
    taxIncluded: true,
  });
  assert.equal(okItem.name, "'=CMD|calc");
  assert.equal(okItem.subtotal, 1255);
  assert.deepEqual(okItem.taxPair, { zh: '含税', ru: 'с НДС' });

  const unclear = buildQuotationLineItem({ name: 'Valve', unclearAmount: true });
  assert.equal(unclear.status, 'NEEDS_VERIFICATION');
  assert.equal(unclear.subtotal, null);

  const neg = trackNegotiationRounds([{ amount: 1000, note: 'R1' }]);
  const r2 = neg.addOffer(920, 'R2');
  assert.equal(r2[1].deltaFromPrev, -80);
  const undone = neg.undoLast();
  assert.equal(undone.length, 1);

  const parsed = parseRussianServiceAndAddress('г. Москва, МФЦ, окно № 4, Ёлкино');
  assert.equal(parsed.windowZh, '4号服务窗口');
  assert.equal(parsed.city, 'Москва');
  assert.ok(parsed.exactSpelling.includes('Ёлкино'));
  assert.ok(parsed.looseSearchKey.includes('елкино'));
});

test('H01-H07: OCR menu price alignment, subtitle non-negative/overlap guard & project glossary priority', () => {
  const menu = alignMenuRowsAndPrices([
    { id: 'd1', x: 10, y: 100, text: 'Борщ' },
    { id: 'p1', x: 260, y: 103, text: '450 ₽' },
    { id: 'd2', x: 10, y: 150, text: 'Пельмени' },
    { id: 'p2', x: 255, y: 148, text: '520 руб.' },
  ]);
  assert.equal(menu[0].price, '450 ₽');
  assert.equal(menu[1].price, '520 руб.');

  const sub = validateSubtitleTimeline([
    { id: 1, startMs: 1000, endMs: 800, text: 'neg' },
    { id: 2, startMs: 1100, endMs: 2500, text: 'overlap' },
  ]);
  assert.equal(sub.cues[0].clampedNegativeDuration, true);
  assert.ok(sub.cues[0].endMs > sub.cues[0].startMs);
  assert.equal(sub.overlaps.length, 1);
  assert.equal(sub.overlaps[0].prevId, 1);

  const term = resolveTerminologyConflict(
    'падеж',
    { падеж: '格位（项目专有）' },
    { падеж: '格' }
  );
  assert.equal(term.selected.source, 'project');
  assert.equal(term.hasConflict, true);
  assert.equal(term.candidates.length, 2);
});

test('I01-I08: atomic redemption rollback, expired favorites access, storage guard & feedback/license ops', () => {
  const used = new Set();
  const failRes = executeAtomicRedemption({
    code: 'PROMO-1',
    usedCodes: used,
    grantEntitlement: () => false,
  });
  assert.equal(failRes.ok, false);
  assert.equal(failRes.rolledBack, true);
  assert.equal(used.has('PROMO-1'), false);

  const okRes = executeAtomicRedemption({
    code: 'PROMO-1',
    usedCodes: used,
    grantEntitlement: () => true,
  });
  assert.equal(okRes.ok, true);
  assert.equal(used.has('PROMO-1'), true);

  const expired = evaluateExpiredMembershipAccess({ isPro: true, expired: true });
  assert.equal(expired.canUseProQuota, false);
  assert.equal(expired.canReadOwnFavorites, true);

  const storage = checkDownloadAndStorageGuard({
    requiredBytes: 100_000_000,
    availableBytes: 90_000_000,
    interrupted: true,
  });
  assert.equal(storage.allowed, false);
  assert.equal(storage.shouldCleanupPartialFiles, true);
  assert.ok(storage.shortfallBytes > 0);

  const ops = classifyFeedbackAndFailure({
    category: '付费',
    message: '联系 test@example.com 或 +79991234567',
    licenseExpiresAtIso: '2026-12-20T00:00:00Z',
    nowIso: '2026-12-28T00:00:00Z',
    errorKind: 'permission',
  });
  assert.equal(ops.category, '付费');
  assert.ok(ops.redactedMessage.includes('[REDACTED_EMAIL]'));
  assert.ok(ops.redactedMessage.includes('[REDACTED_PHONE]'));
  assert.equal(ops.licenseStatus, 'EXPIRED_BLOCK_DISTRIBUTION');
  assert.equal(ops.failureBucket, '平台无权限');
});
