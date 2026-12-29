import test from 'node:test';
import assert from 'node:assert/strict';
import {
  validateEnvBindings,
  verifySignedRequestWindow,
  createCircuitBreaker,
  resolveOfflineFallbackState,
  computeDynamicFontScale,
  buildA11yStatusAnnouncement,
  saveCrashRecoveryDraft,
  restoreCrashRecoveryDraft,
} from '../src/r2_security_ux_complete.mjs';
import {
  applyVowelReductionHint,
  analyzeConsonantAssimilation,
  lookupPrepositionCases,
  expandRussianAbbreviation,
  classifyRegisterPair,
  rankPolysemousSenses,
} from '../src/r2_russian_deep_complete.mjs';
import {
  calibrateDiagnosticConfidence,
  clusterWeakTopics,
  evaluateStreakWithFreeze,
  scoreShadowingRhythm,
  annotateRussianEssayErrors,
  computeWeightedMasteryScore,
} from '../src/r2_learning_exam_complete.mjs';
import {
  validateRussianPostalCode,
  buildCustomsChecklist,
  MEDICAL_EMERGENCY_PHRASES,
  verifyBilingualSubtitleAlignment,
  deterministicRolloutBucket,
  isUserInRollout,
  validateAntiCheatRedeemRate,
  buildReleaseReadinessGate,
} from '../src/r2_trade_ocr_ops_complete.mjs';

test('R2-A/B: env validator, replay nonce, circuit breaker, offline fallback, font scale, a11y & crash draft', () => {
  const envCheck = validateEnvBindings({ DB_ID: '00000000-0000', API_URL: '' }, ['DB_ID', 'API_URL']);
  assert.equal(envCheck.ok, false);
  assert.deepEqual(envCheck.missing, ['API_URL']);
  assert.deepEqual(envCheck.placeholders, ['DB_ID']);

  const nonces = new Set();
  assert.equal(verifySignedRequestWindow({ timestampMs: 1000, nowMs: 1500, nonce: 'abcdef1234567890', seenNonces: nonces }).ok, true);
  assert.equal(verifySignedRequestWindow({ timestampMs: 1000, nowMs: 1500, nonce: 'abcdef1234567890', seenNonces: nonces }).reason, 'NONCE_REPLAYED');

  const cb = createCircuitBreaker({ failureThreshold: 2, cooldownMs: 5000 });
  assert.equal(cb.canPass(0), true);
  cb.recordFailure(0);
  cb.recordFailure(100);
  assert.equal(cb.canPass(200), false);
  assert.equal(cb.canPass(6000), true);

  assert.equal(resolveOfflineFallbackState({ networkAvailable: false, hasLocalCache: true, cacheAgeMs: 10 * 86400_000 }).staleWarning, true);
  assert.equal(computeDynamicFontScale({ basePt: 16, scaleFactor: 1.6 }).expandToFullPage, true);
  assert.ok(buildA11yStatusAnnouncement({ status: 'error', errorCode: 'E429', locale: 'ru' }).includes('E429'));

  const store = new Map();
  saveCrashRecoveryDraft(store, 'k1', { text: 'привет' });
  assert.deepEqual(restoreCrashRecoveryDraft(store, 'k1'), { text: 'привет' });
});

test('R2-C/D: vowel reduction, consonant assimilation, preposition cases, abbreviations, register & sense ranking', () => {
  const red = applyVowelReductionHint('молоко́');
  assert.equal(red.stressedVowel, 'о');
  assert.equal(red.akanieLikely, true);

  const assim = analyzeConsonantAssimilation('дуб');
  assert.equal(assim.wordFinalDevoiced, 'п');

  assert.deepEqual(lookupPrepositionCases('без'), ['genitive']);
  assert.ok(expandRussianAbbreviation('т. д.').includes('так далее'));
  assert.equal(classifyRegisterPair('кушать').formalAlt, 'есть');

  const ranked = rankPolysemousSenses(
    [
      { gloss: 'a', domain: 'general', frequency: 10 },
      { gloss: 'b', domain: 'trade', frequency: 3 },
    ],
    'trade'
  );
  assert.equal(ranked[0].gloss, 'b');
});

test('R2-E/F: diagnostic confidence, weak clustering, streak freeze, shadowing rhythm, essay & mastery score', () => {
  assert.equal(calibrateDiagnosticConfidence(new Array(18).fill('a'), 20).confidence, 'high');
  const clusters = clusterWeakTopics([{ topic: 'cases', weight: 2 }, { topic: 'stress', weight: 1 }, { topic: 'cases', weight: 3 }]);
  assert.equal(clusters[0].topic, 'cases');
  assert.equal(clusters[0].score, 5);

  const streak = evaluateStreakWithFreeze({ activeDays: ['2026-12-25', '2026-12-27', '2026-12-28'], freezeTokens: 1 });
  assert.equal(streak.streak, 3);
  assert.equal(streak.freezesUsed, 1);

  assert.equal(scoreShadowingRhythm({ targetDurationMs: 2000, actualDurationMs: 2050 }).paceLabel, 'good');
  const essay = annotateRussianEssayErrors('я знаю что это тест , ok');
  assert.ok(essay.issueCount >= 2);

  assert.equal(computeWeightedMasteryScore({ accuracy: 0.9, retentionRate: 0.85, speedFactor: 0.9 }).mastered, true);
});

test('R2-G/H/I: postal validator, customs checklist, medical phrases, subtitle align, rollout & release gate', () => {
  assert.equal(validateRussianPostalCode('101000').valid, true);
  assert.equal(validateRussianPostalCode('1010').valid, false);
  assert.ok(buildCustomsChecklist('CIF').requiredDocuments.some((d) => d.includes('Insurance')));
  assert.ok(MEDICAL_EMERGENCY_PHRASES.length >= 4);

  const aligned = verifyBilingualSubtitleAlignment([{ startMs: 1000 }], [{ startMs: 1120 }], 300);
  assert.equal(aligned.aligned, true);
  const drifted = verifyBilingualSubtitleAlignment([{ startMs: 1000 }], [{ startMs: 1600 }], 300);
  assert.equal(drifted.aligned, false);

  const bucketA = deterministicRolloutBucket('user-42');
  const bucketB = deterministicRolloutBucket('user-42');
  assert.equal(bucketA, bucketB);
  assert.equal(isUserInRollout('user-42', 0), false);
  assert.equal(isUserInRollout('user-42', 100), true);

  assert.equal(validateAntiCheatRedeemRate({ attemptsInWindow: 5, maxAttempts: 5 }).allowed, false);
  assert.equal(buildReleaseReadinessGate({ testsPassed: 10, totalTests: 10, hasUnencryptedSql: false, billingEnabled: false }).ready, true);
  assert.equal(buildReleaseReadinessGate({ testsPassed: 10, totalTests: 10, hasUnencryptedSql: true, billingEnabled: false }).ready, false);
});
