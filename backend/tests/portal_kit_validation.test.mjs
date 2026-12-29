import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

test('I05/R2-I06 portal kit: HTML matches portal-content-pack.json, enforces a11y & zero insecure links', () => {
  const html = fs.readFileSync(new URL('../../portal/index.html', import.meta.url), 'utf8');
  const pack = JSON.parse(fs.readFileSync(new URL('../data/portal-content-pack.json', import.meta.url), 'utf8'));

  assert.equal(/http:\/\//i.test(html), false, 'Portal HTML must not contain insecure http:// URLs');
  assert.ok(html.includes(pack.policyVersion), 'Policy version must match portal-content-pack.json');
  assert.ok(html.includes(pack.products[0].releaseChannels.ios.version), 'iOS version must match');
  assert.ok(html.includes('test_build_only'), 'iOS must explicitly state test_build_only');
  assert.ok(html.includes(pack.products[0].releaseChannels.android.version), 'Android version must match');
  assert.ok(html.includes('aria-label="产品统一导航"'), 'Must include accessible nav landmark');
  assert.ok(html.includes('id="langToggle"'), 'Must include zh/ru language switcher');
  assert.ok(html.includes('id="faqSearch"'), 'Must include searchable bilingual FAQ');
  assert.ok(html.includes('无需购买会员'), 'Must clearly state free account deletion');
});
