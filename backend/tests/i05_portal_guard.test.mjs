import test from "node:test";
import assert from "node:assert/strict";

import {
  APPROVED_PORTAL_CHANNELS,
  validatePortalRedirectUrl,
  verifyReleaseDescriptor,
} from "../src/portal_link_guard.mjs";

test("I05-09/10: approved portal entries cover only pangyi-ios and pangyi-android", () => {
  const ids = APPROVED_PORTAL_CHANNELS.map((c) => c.id);
  assert.deepEqual(ids, ["pangyi-ios", "pangyi-android"]);
});

test("I05-11/12/13: blocks tokens, user text, insecure protocols, and untrusted origins", () => {
  assert.equal(validatePortalRedirectUrl("https://pangyi.app/download?token=abc").allowed, false);
  assert.equal(validatePortalRedirectUrl("https://pangyi.app/download?translation=hello").allowed, false);
  assert.equal(validatePortalRedirectUrl("https://pangyi.app/#jwt=xyz").allowed, false);
  assert.equal(validatePortalRedirectUrl("http://pangyi.app/").allowed, false);
  assert.equal(validatePortalRedirectUrl("https://evil.example/steal").allowed, false);

  const ok = validatePortalRedirectUrl("https://pangyi.app/docs?resource_id=r1&lang=ru&extra=drop");
  assert.equal(ok.allowed, true);
  assert.equal(ok.url, "https://pangyi.app/docs?resource_id=r1&lang=ru");

  const fallback = validatePortalRedirectUrl("https://evil.example/x", { fallbackUrl: "https://pangyi.app/safe" });
  assert.equal(fallback.fallbackUrl, "https://pangyi.app/safe");
});

test("I05-02/03/04: release descriptor requires valid platform, channel, semver, sha256 & allowed HTTPS URL", () => {
  const bad = verifyReleaseDescriptor({
    platform: "android",
    channel: "beta",
    version: "3.9.2",
    sha256: "short",
    downloadUrl: "http://example.com/app.apk",
  });
  assert.equal(bad.valid, false);
  assert.ok(bad.errors.length >= 3);

  const good = verifyReleaseDescriptor({
    platform: "android",
    channel: "release",
    version: "v3.9.2",
    sha256: "a".repeat(64),
    downloadUrl: "https://github.com/russianhub/pangyi-android/releases/tag/v3.9.2",
  });
  assert.equal(good.valid, true);
  assert.deepEqual(good.errors, []);
});
