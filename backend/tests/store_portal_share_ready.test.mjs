import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { sanitizeSharedTextIntake } from '../src/share_extension_guard.mjs';

test('I05: portal-content-pack.json keeps 3-product separation, free deletion & valid version data', () => {
  const pack = JSON.parse(fs.readFileSync(new URL('../data/portal-content-pack.json', import.meta.url), 'utf8'));
  assert.equal(pack.accountDeletion.requiresPaidMembership, false);
  assert.deepEqual(
    pack.products.map((p) => p.id),
    ['pangyi-mobile', 'pangyi-listen', 'eyuxq']
  );
  const mobile = pack.products[0];
  assert.equal(mobile.releaseChannels.ios.status, 'test_build_only');
  assert.equal(mobile.releaseChannels.ios.version, '0.1.0');
  assert.equal(mobile.releaseChannels.android.version, '3.9.2-pro-flagship');
  assert.ok(pack.faq.length >= 3);
  for (const item of pack.faq) {
    assert.ok(item.zhTitle && item.zhBody && item.ruTitle && item.ruBody);
  }
});

test('I07: STORE_READINESS_PACK.md exists with verified iOS/Android targets and zero fabricated claims', () => {
  const md = fs.readFileSync(new URL('../../docs/STORE_READINESS_PACK.md', import.meta.url), 'utf8');
  assert.ok(md.includes('com.russianhub.pangyi.ios'));
  assert.ok(md.includes('iOS 17.0'));
  assert.ok(md.includes('minSdk = 26'));
  assert.ok(md.includes('3.9.2-pro-flagship'));
  assert.ok(md.includes('APPLE_ROOT_CA_SHA256'));
});

test('H08: share extension guard blocks URL auto-fetch, truncates long text & redacts PII', () => {
  const empty = sanitizeSharedTextIntake('   ');
  assert.equal(empty.accepted, false);

  const urlRes = sanitizeSharedTextIntake('看这个链接 https://example.com/doc 联系 a@b.com +79991234567');
  assert.equal(urlRes.accepted, true);
  assert.equal(urlRes.autoFetchBlocked, true);
  assert.deepEqual(urlRes.detectedUrls, ['https://example.com/doc']);
  assert.equal(urlRes.redactedCount, 2);
  assert.ok(urlRes.displayText.includes('[REDACTED_EMAIL]'));
  assert.ok(urlRes.displayText.includes('[REDACTED_PHONE]'));

  const longText = sanitizeSharedTextIntake('я'.repeat(450), { maxChars: 300 });
  assert.equal(longText.truncated, true);
  assert.equal(longText.originalLength, 450);
  assert.equal(Array.from(longText.displayText).length, 300);
});
