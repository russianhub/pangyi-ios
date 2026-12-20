import test from "node:test";
import assert from "node:assert/strict";
import {
  computeExpectedSignature,
  verifyClientSignature,
  checkIpRateLimit,
  checkRuntimeIntegrityHeader,
  issueAttestationChallenge,
  applySecurityHeaders,
  resetSecurityGuardStateForTests
} from "../src/security_guard.mjs";

test("PY-HMAC-V1 cross-platform vector matches Swift PangyiRequestSigner", async () => {
  const sig = await computeExpectedSignature({
    method: "POST",
    pathname: "/v1/arena/register",
    timestamp: "1766201600",
    nonce: "0123456789abcdef0123456789abcdef",
    rawBody: "{\"username\":\"pangyi_vip\"}"
  });
  assert.equal(sig, "765ed66932163d494381fa428b85f688d4b8ae885bdf983d36a37e7b15725153");
});

test("verifyClientSignature enforces valid signature, blocks replay, expiry, and body tampering", async () => {
  resetSecurityGuardStateForTests();
  const env = { REQUIRE_CLIENT_SIGNATURE: "true" };
  const rawBody = "{\"username\":\"pangyi_vip\"}";
  const ts = "1766201600";
  const nonce = "abcdef0123456789abcdef0123456789";
  const sig = await computeExpectedSignature({
    method: "POST",
    pathname: "/v1/arena/register",
    timestamp: ts,
    nonce,
    rawBody,
    env
  });

  const makeReq = (overrideHeaders = {}) =>
    new Request("https://pangyi-ios-api.knm376870.workers.dev/v1/arena/register", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-PY-Client": "ios-v2",
        "X-PY-Timestamp": ts,
        "X-PY-Nonce": nonce,
        "X-PY-Signature": sig,
        ...overrideHeaders
      },
      body: rawBody
    });

  // 1. Valid request succeeds
  const ok = await verifyClientSignature(makeReq(), "/v1/arena/register", rawBody, env, 1766201610 * 1000);
  assert.equal(ok.ok, true);

  // 2. Replayed nonce is rejected
  const replay = await verifyClientSignature(makeReq(), "/v1/arena/register", rawBody, env, 1766201611 * 1000);
  assert.equal(replay.ok, false);
  assert.equal(replay.status, 401);
  assert.equal(replay.error, "signature_replayed");

  // 3. Expired timestamp (>300s skew) is rejected
  const expired = await verifyClientSignature(
    makeReq({ "X-PY-Nonce": "11112222333344445555666677778888" }),
    "/v1/arena/register",
    rawBody,
    env,
    (1766201600 + 301) * 1000
  );
  assert.equal(expired.ok, false);
  assert.equal(expired.error, "signature_expired");

  // 4. Tampered body fails HMAC check
  const tampered = await verifyClientSignature(
    makeReq({ "X-PY-Nonce": "99998888777766665555444433332222" }),
    "/v1/arena/register",
    "{\"username\":\"hijacked\"}",
    env,
    1766201612 * 1000
  );
  assert.equal(tampered.ok, false);
  assert.equal(tampered.error, "invalid_client_signature");

  // 5. Missing signature rejected when REQUIRE_CLIENT_SIGNATURE=true
  const unsignedReq = new Request("https://pangyi-ios-api.knm376870.workers.dev/v1/wordbooks", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: "{}"
  });
  const missing = await verifyClientSignature(unsignedReq, "/v1/wordbooks", "{}", env, 1766201612 * 1000);
  assert.equal(missing.ok, false);
  assert.equal(missing.status, 401);
});

test("checkIpRateLimit enforces per-IP burst cap and applySecurityHeaders sets hardening headers", () => {
  resetSecurityGuardStateForTests();
  const req = new Request("https://pangyi-ios-api.knm376870.workers.dev/v1/arena/login", {
    method: "POST",
    headers: { "cf-connecting-ip": "198.51.100.42" }
  });
  const env = { AUTH_RATE_LIMIT_PER_MIN: "3" };
  assert.equal(checkIpRateLimit(req, "/v1/arena/login", env, 10000).allowed, true);
  assert.equal(checkIpRateLimit(req, "/v1/arena/login", env, 10100).allowed, true);
  assert.equal(checkIpRateLimit(req, "/v1/arena/login", env, 10200).allowed, true);
  const blocked = checkIpRateLimit(req, "/v1/arena/login", env, 10300);
  assert.equal(blocked.allowed, false);
  assert.ok(blocked.retryAfterSeconds >= 1);

  const secured = applySecurityHeaders(new Response("{}", { status: 200 }));
  assert.equal(secured.headers.get("X-Content-Type-Options"), "nosniff");
  assert.equal(secured.headers.get("X-Frame-Options"), "DENY");
  assert.equal(secured.headers.get("X-Robots-Tag"), "noindex, nofollow");
  assert.ok(secured.headers.get("X-Pangyi-Copyright")?.includes("Pangyi"));
});

test("checkRuntimeIntegrityHeader blocks flagged clients when enabled and issueAttestationChallenge returns 64-hex nonce", async () => {
  const flaggedReq = new Request("https://pangyi-ios-api.knm376870.workers.dev/v1/lookup", {
    method: "POST",
    headers: { "X-PY-Integrity": "v=1;env=prod;state=flagged;attest=yes;vault=on" }
  });
  assert.equal(checkRuntimeIntegrityHeader(flaggedReq, { BLOCK_TAMPERED_CLIENTS: "false" }).ok, true);
  const blocked = checkRuntimeIntegrityHeader(flaggedReq, { BLOCK_TAMPERED_CLIENTS: "true" });
  assert.equal(blocked.ok, false);
  assert.equal(blocked.status, 403);
  assert.equal(blocked.error, "client_integrity_failed");

  const cleanReq = new Request("https://pangyi-ios-api.knm376870.workers.dev/v1/lookup", {
    method: "POST",
    headers: { "X-PY-Integrity": "v=1;env=prod;state=clean;attest=yes;vault=on" }
  });
  assert.equal(checkRuntimeIntegrityHeader(cleanReq, { BLOCK_TAMPERED_CLIENTS: "true" }).ok, true);

  const ch = await issueAttestationChallenge(1766201600 * 1000);
  assert.match(ch.challenge, /^[0-9a-f]{64}$/);
  assert.equal(ch.ttlSeconds, 180);
});
