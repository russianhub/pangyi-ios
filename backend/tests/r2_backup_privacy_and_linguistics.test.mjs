import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {
  auditBackupAndWorkflowAntiRecurrence,
  luhnCheck,
  classifyTranslationPrivacyDlp,
} from '../src/r2_backup_and_privacy_guard.mjs';
import {
  classifyRussianParticipleOrGerund,
  lookupFalseFriend,
  smoothReviewBacklog,
  lookupIncoterm,
} from '../src/r2_linguistics_and_learning_engine.mjs';

test('R2-A: live repo backup_d1.sh, deploy-worker.yml & wrangler.toml pass anti-recurrence audit', () => {
  const backupScript = fs.readFileSync(new URL('../scripts/backup_d1.sh', import.meta.url), 'utf8');
  const workflowYaml = fs.readFileSync(new URL('../../.github/workflows/deploy-worker.yml', import.meta.url), 'utf8');
  const wranglerToml = fs.readFileSync(new URL('../wrangler.toml', import.meta.url), 'utf8');

  const res = auditBackupAndWorkflowAntiRecurrence({ backupScript, workflowYaml, wranglerToml });
  assert.equal(res.ok, true, `Anti-recurrence issues: ${res.issues.join(', ')}`);

  const badRes = auditBackupAndWorkflowAntiRecurrence({
    backupScript: 'echo backup',
    workflowYaml: 'uses: actions/upload-artifact@v4\n  path: backups/dump.sql',
    wranglerToml: 'TRANSLATE_CACHE_ENABLED = "true"',
  });
  assert.equal(badRes.ok, false);
  assert.ok(badRes.issues.includes('MISSING_UMASK_077'));
  assert.ok(badRes.issues.includes('UNENCRYPTED_DB_ARTIFACT_PATH'));
  assert.ok(badRes.issues.includes('TRANSLATE_CACHE_ENABLED_BY_DEFAULT'));
});

test('R2-A: translation privacy DLP blocks PII, Luhn card, RU gov IDs, secrets & contracts', () => {
  assert.equal(luhnCheck('4532015112830366'), true);
  assert.equal(luhnCheck('4532015112830367'), false);

  assert.equal(classifyTranslationPrivacyDlp('Доброе утро').allowPublicCache, true);
  assert.ok(classifyTranslationPrivacyDlp('联系 user@example.com').reasons.includes('EMAIL'));
  assert.ok(classifyTranslationPrivacyDlp('4532 0151 1283 0366').reasons.includes('BANK_CARD_LUHN'));
  assert.ok(classifyTranslationPrivacyDlp('ИНН 7707083893').reasons.includes('RU_GOV_ID'));
  assert.ok(classifyTranslationPrivacyDlp('Цена с НДС 1000 руб').reasons.includes('PRIVATE_BUSINESS_OR_DOC'));
  assert.ok(classifyTranslationPrivacyDlp('Bearer abcdef123456789').reasons.includes('SECRET_OR_TOKEN'));
});

test('R2-C/D/E/G: participles, false friends, SM-2 backlog smoothing & Incoterms 2020', () => {
  assert.equal(classifyRussianParticipleOrGerund('читающий').kind, 'participle_active');
  assert.equal(classifyRussianParticipleOrGerund('прочитавший').tense, 'past');
  assert.equal(classifyRussianParticipleOrGerund('написанный').kind, 'participle_passive');
  assert.equal(classifyRussianParticipleOrGerund('прочитав').kind, 'gerund');

  const ff = lookupFalseFriend('магазин');
  assert.equal(ff.rightZh, '商店');
  assert.equal(ff.wrongZh, '杂志');

  const items = Array.from({ length: 12 }, (_, i) => ({ id: i, dueDay: 1 }));
  const smoothed = smoothReviewBacklog(items, { dailyCap: 5, days: 3 });
  assert.equal(smoothed.buckets[0].items.length, 5);
  assert.equal(smoothed.buckets[1].items.length, 5);
  assert.equal(smoothed.buckets[2].items.length, 2);
  assert.equal(smoothed.overflowCount, 0);

  const cif = lookupIncoterm('cif');
  assert.equal(cif.freightBy, 'seller');
  assert.equal(cif.insuranceBy, 'seller');
  assert.equal(lookupIncoterm('ddp').sellerRiskEnd, '目的国完税交货');
});
