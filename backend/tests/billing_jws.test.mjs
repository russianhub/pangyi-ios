import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

if (!globalThis.crypto) globalThis.crypto = webcrypto;

import { verifyAppleStoreKitJws, sha256HexBytes } from "../src/apple_jws.mjs";
import { handleBillingRequest } from "../src/billing.mjs";

const BUNDLE_ID = "com.russianhub.pangyi.ios";
const PRODUCT_ID = "com.russianhub.pangyi.ios.pro.lifetime";

function b64url(input) {
  const bytes = input instanceof Uint8Array ? input : new TextEncoder().encode(input);
  return Buffer.from(bytes).toString("base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

async function signJws(header, payload, privateKey) {
  const h = b64url(JSON.stringify(header));
  const p = b64url(JSON.stringify(payload));
  const signingInput = new TextEncoder().encode(`${h}.${p}`);
  const sig = new Uint8Array(
    await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, privateKey, signingInput)
  );
  return `${h}.${p}.${b64url(sig)}`;
}

async function createP256KeyPair() {
  return crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
}

function makeFakeUserJwt(userId) {
  // Minimal mock helper for auth check testing via env.DB mock
  return { userId };
}

test("verifyAppleStoreKitJws rejects missing, malformed, and non-ES256 JWS", async () => {
  const rMissing = await verifyAppleStoreKitJws("", { expectedProductId: PRODUCT_ID, expectedBundleId: BUNDLE_ID });
  assert.equal(rMissing.ok, false);
  assert.equal(rMissing.error, "missing_jws_representation");

  const rBad = await verifyAppleStoreKitJws("not.a.valid", { expectedProductId: PRODUCT_ID, expectedBundleId: BUNDLE_ID });
  assert.equal(rBad.ok, false);

  const hs256 = `${b64url(JSON.stringify({ alg: "HS256" }))}.${b64url(JSON.stringify({ productId: PRODUCT_ID, bundleId: BUNDLE_ID }))}.${b64url("sig")}`;
  const rAlg = await verifyAppleStoreKitJws(hs256, { expectedProductId: PRODUCT_ID, expectedBundleId: BUNDLE_ID });
  assert.equal(rAlg.ok, false);
  assert.equal(rAlg.error, "unsupported_jws_alg");
});

test("verifyAppleStoreKitJws fails closed when x5c root pin is not configured", async () => {
  const jws = `${b64url(JSON.stringify({ alg: "ES256", x5c: ["AA==", "AQ=="] }))}.${b64url(JSON.stringify({ productId: PRODUCT_ID, bundleId: BUNDLE_ID }))}.${b64url(new Uint8Array(64))}`;
  const res = await verifyAppleStoreKitJws(jws, {
    expectedProductId: PRODUCT_ID,
    expectedBundleId: BUNDLE_ID,
    env: {}
  });
  assert.equal(res.ok, false);
  assert.equal(res.status, 503);
  assert.equal(res.error, "apple_root_pin_not_configured");
});

test("verifyAppleStoreKitJws verifies valid ES256 signature and rejects tampered/mismatched/revoked claims", async () => {
  const { publicKey, privateKey } = await createP256KeyPair();
  const claims = {
    productId: PRODUCT_ID,
    bundleId: BUNDLE_ID,
    transactionId: "2000000123456789",
    originalTransactionId: "2000000123456789",
    environment: "Sandbox",
    purchaseDate: Date.now()
  };

  const validJws = await signJws({ alg: "ES256" }, claims, privateKey);
  const okRes = await verifyAppleStoreKitJws(validJws, {
    expectedProductId: PRODUCT_ID,
    expectedBundleId: BUNDLE_ID,
    expectedTransactionId: "2000000123456789",
    trustedPublicKey: publicKey
  });
  assert.equal(okRes.ok, true);
  assert.equal(okRes.verifiedEnvironment, "sandbox");
  assert.equal(okRes.jwsSha256.length, 64);

  // Tamper payload without re-signing
  const parts = validJws.split(".");
  const tamperedPayload = b64url(JSON.stringify({ ...claims, productId: "com.russianhub.pangyi.ios.pro.yearly" }));
  const tamperedRes = await verifyAppleStoreKitJws(`${parts[0]}.${tamperedPayload}.${parts[2]}`, {
    expectedProductId: PRODUCT_ID,
    expectedBundleId: BUNDLE_ID,
    trustedPublicKey: publicKey
  });
  assert.equal(tamperedRes.ok, false);
  assert.equal(tamperedRes.error, "invalid_jws_signature");

  // Valid signature but mismatched productId
  const wrongProdRes = await verifyAppleStoreKitJws(validJws, {
    expectedProductId: "com.russianhub.pangyi.ios.pro.monthly",
    expectedBundleId: BUNDLE_ID,
    trustedPublicKey: publicKey
  });
  assert.equal(wrongProdRes.ok, false);
  assert.equal(wrongProdRes.error, "jws_product_mismatch");

  // Valid signature but mismatched bundleId
  const wrongBundleRes = await verifyAppleStoreKitJws(validJws, {
    expectedProductId: PRODUCT_ID,
    expectedBundleId: "com.evil.app",
    trustedPublicKey: publicKey
  });
  assert.equal(wrongBundleRes.ok, false);
  assert.equal(wrongBundleRes.error, "jws_bundle_mismatch");

  // Valid signature but mismatched transactionId
  const wrongTxRes = await verifyAppleStoreKitJws(validJws, {
    expectedProductId: PRODUCT_ID,
    expectedBundleId: BUNDLE_ID,
    expectedTransactionId: "999999",
    trustedPublicKey: publicKey
  });
  assert.equal(wrongTxRes.ok, false);
  assert.equal(wrongTxRes.error, "jws_transaction_mismatch");

  // Revoked transaction
  const revokedJws = await signJws({ alg: "ES256" }, { ...claims, revocationDate: Date.now() }, privateKey);
  const revokedRes = await verifyAppleStoreKitJws(revokedJws, {
    expectedProductId: PRODUCT_ID,
    expectedBundleId: BUNDLE_ID,
    trustedPublicKey: publicKey
  });
  assert.equal(revokedRes.ok, false);
  assert.equal(revokedRes.status, 403);
  assert.equal(revokedRes.error, "jws_transaction_revoked");
});

test("verifyAppleStoreKitJws verifies full X.509 x5c EC P-256 chain against pinned root and rejects untrusted root", async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-jws-test-"));
  try {
    const rootKey = path.join(tmpDir, "root.key");
    const rootCert = path.join(tmpDir, "root.pem");
    const rootDer = path.join(tmpDir, "root.der");
    const leafKey = path.join(tmpDir, "leaf.key");
    const leafCsr = path.join(tmpDir, "leaf.csr");
    const leafCert = path.join(tmpDir, "leaf.pem");
    const leafDer = path.join(tmpDir, "leaf.der");

    execFileSync("openssl", ["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", rootKey]);
    execFileSync("openssl", ["req", "-x509", "-new", "-key", rootKey, "-sha256", "-days", "2", "-subj", "/CN=Test Apple Root CA", "-out", rootCert]);
    execFileSync("openssl", ["x509", "-in", rootCert, "-outform", "DER", "-out", rootDer]);

    execFileSync("openssl", ["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", leafKey]);
    execFileSync("openssl", ["req", "-new", "-key", leafKey, "-subj", "/CN=Test StoreKit Leaf", "-out", leafCsr]);
    execFileSync("openssl", ["x509", "-req", "-in", leafCsr, "-CA", rootCert, "-CAkey", rootKey, "-CAcreateserial", "-sha256", "-days", "2", "-out", leafCert]);
    execFileSync("openssl", ["x509", "-in", leafCert, "-outform", "DER", "-out", leafDer]);

    const pkcs8Pem = execFileSync("openssl", ["pkcs8", "-topk8", "-inform", "PEM", "-outform", "DER", "-in", leafKey, "-nocrypt"]);
    const leafPrivateKey = await crypto.subtle.importKey(
      "pkcs8",
      pkcs8Pem,
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"]
    );

    const rootBytes = fs.readFileSync(rootDer);
    const leafBytes = fs.readFileSync(leafDer);
    const rootPin = await sha256HexBytes(rootBytes);

    const jws = await signJws(
      { alg: "ES256", x5c: [leafBytes.toString("base64"), rootBytes.toString("base64")] },
      { productId: PRODUCT_ID, bundleId: BUNDLE_ID, transactionId: "tx_x5c_1", originalTransactionId: "tx_x5c_1", environment: "Production", purchaseDate: Date.now() },
      leafPrivateKey
    );

    // Valid pinned root
    const validRes = await verifyAppleStoreKitJws(jws, {
      expectedProductId: PRODUCT_ID,
      expectedBundleId: BUNDLE_ID,
      expectedTransactionId: "tx_x5c_1",
      env: { APPLE_ROOT_CA_SHA256: rootPin }
    });
    assert.equal(validRes.ok, true);
    assert.equal(validRes.verifiedEnvironment, "production");

    // Wrong root pin
    const untrustedRes = await verifyAppleStoreKitJws(jws, {
      expectedProductId: PRODUCT_ID,
      expectedBundleId: BUNDLE_ID,
      env: { APPLE_ROOT_CA_SHA256: "0".repeat(64) }
    });
    assert.equal(untrustedRes.ok, false);
    assert.equal(untrustedRes.error, "jws_untrusted_root_certificate");

    // Expired cert check (simulate 10 days in the future)
    const expiredRes = await verifyAppleStoreKitJws(jws, {
      expectedProductId: PRODUCT_ID,
      expectedBundleId: BUNDLE_ID,
      env: { APPLE_ROOT_CA_SHA256: rootPin },
      nowMs: Date.now() + 10 * 86400_000
    });
    assert.equal(expiredRes.ok, false);
    assert.equal(expiredRes.error, "jws_certificate_expired");
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

import { handleRequest } from "../src/worker.mjs";
import { getStoreKitTestFixture } from "./helpers/apple_jws_fixture.mjs";

function makeInMemoryBillingEnv(fixture, extra = {}) {
  const txs = new Map();
  const entitlements = new Map();
  const users = new Map([
    ["u_a", { id: "u_a", username: "a", display_name: "A" }],
    ["u_b", { id: "u_b", username: "b", display_name: "B" }]
  ]);
  const DB = {
    prepare(sql) {
      let params = [];
      return {
        bind(...p) { params = p; return this; },
        async first() {
          if (sql.includes("FROM users WHERE id =")) {
            return users.get(params[0]) || null;
          }
          if (sql.includes("FROM entitlement_transactions WHERE transaction_id =")) {
            return txs.get(`tx:${params[0]}`) || null;
          }
          if (sql.includes("FROM entitlement_transactions WHERE original_transaction_id =")) {
            return txs.get(`orig:${params[0]}`) || null;
          }
          if (sql.includes("FROM user_entitlements WHERE user_id =")) {
            return entitlements.get(params[0]) || null;
          }
          if (sql.includes("FROM user_daily_usage")) {
            return { used_count: 0 };
          }
          return null;
        },
        async run() {
          if (sql.includes("INSERT OR IGNORE INTO entitlement_transactions") || sql.includes("INSERT OR REPLACE INTO entitlement_transactions")) {
            const [txId, origId, userId, productId, environment, purchasedAt, expiresAt, jwsSha256] = params;
            const row = { transaction_id: txId, original_transaction_id: origId, user_id: userId, product_id: productId, environment, purchased_at: purchasedAt, expires_at: expiresAt, raw_jws_sha256: jwsSha256 };
            txs.set(`tx:${txId}`, row);
            txs.set(`orig:${origId}`, row);
          } else if (sql.includes("INSERT OR REPLACE INTO user_entitlements") || sql.includes("INSERT INTO user_entitlements")) {
            const [userId, tier, planId, source, status, isLifetime, expiresAt] = params;
            entitlements.set(userId, { user_id: userId, tier, plan_id: planId, source, status, is_lifetime: isLifetime, expires_at: expiresAt });
          }
          return { meta: { changes: 1 } };
        },
        async all() { return { results: [] }; }
      };
    }
  };
  return {
    env: {
      ENVIRONMENT: "production",
      APPLE_ROOT_CA_SHA256: fixture.rootPin,
      AUTH_JWT_SECRET: "jws-unit-secret",
      DB,
      ...extra
    },
    txs,
    entitlements
  };
}

async function makeBearerToken(userId, secret) {
  const enc = (s) => Buffer.from(s, "utf8").toString("base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
  const header = enc(JSON.stringify({ alg: "HS256", typ: "JWT" }));
  const payload = enc(JSON.stringify({ sub: userId, exp: Math.floor(Date.now() / 1000) + 3600 }));
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${header}.${payload}`));
  const sigB64 = Buffer.from(new Uint8Array(sig)).toString("base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
  return `${header}.${payload}.${sigB64}`;
}

test("handleBillingRoute /v1/billing/ios/sync enforces production JWS checks (Node 18 mock D1)", async () => {
  const fixture = await getStoreKitTestFixture();
  const { env, txs } = makeInMemoryBillingEnv(fixture, { ALLOW_UNSIGNED_IOS_SYNC: "true" });
  const tokenA = await makeBearerToken("u_a", env.AUTH_JWT_SECRET);
  const tokenB = await makeBearerToken("u_b", env.AUTH_JWT_SECRET);
  const postSync = (token, body) =>
    handleRequest(
      new Request("https://api.test/v1/billing/ios/sync", {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
        body: JSON.stringify(body)
      }),
      env
    );

  const rUnsigned = await postSync(tokenA, {
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_1",
    bundleId: "com.russianhub.pangyi.ios"
  });
  assert.equal(rUnsigned.status, 422);
  assert.equal((await rUnsigned.json()).error, "missing_jws_representation");

  const sbJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_sb",
    originalTransactionId: "tx_sb",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Sandbox",
    purchaseDate: Date.now(),
    expiresDate: Date.now() + 86400_000
  });
  const rSb = await postSync(tokenA, {
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_sb",
    bundleId: "com.russianhub.pangyi.ios",
    jwsRepresentation: sbJws
  });
  assert.equal(rSb.status, 422);
  assert.equal((await rSb.json()).error, "environment_mismatch");

  const expJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.monthly",
    transactionId: "tx_exp",
    originalTransactionId: "tx_exp",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Production",
    purchaseDate: Date.now() - 40 * 86400_000,
    expiresDate: Date.now() - 5000
  });
  const rExp = await postSync(tokenA, {
    productId: "com.russianhub.pangyi.ios.pro.monthly",
    transactionId: "tx_exp",
    bundleId: "com.russianhub.pangyi.ios",
    jwsRepresentation: expJws
  });
  assert.equal(rExp.status, 422);
  assert.equal((await rExp.json()).error, "transaction_expired");

  const validJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_ok_1",
    originalTransactionId: "tx_orig_claim_1",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Production",
    purchaseDate: Date.now(),
    expiresDate: Date.now() + 365 * 86400_000
  });
  const rOk = await postSync(tokenA, {
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_ok_1",
    bundleId: "com.russianhub.pangyi.ios",
    jwsRepresentation: validJws
  });
  assert.equal(rOk.status, 200);
  assert.equal(txs.get("tx:tx_ok_1").original_transaction_id, "tx_orig_claim_1");

  const hijackJws = await fixture.signTransaction({
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_ok_2",
    originalTransactionId: "tx_orig_claim_1",
    bundleId: "com.russianhub.pangyi.ios",
    environment: "Production",
    purchaseDate: Date.now(),
    expiresDate: Date.now() + 365 * 86400_000
  });
  const rHijack = await postSync(tokenB, {
    productId: "com.russianhub.pangyi.ios.pro.yearly",
    transactionId: "tx_ok_2",
    bundleId: "com.russianhub.pangyi.ios",
    jwsRepresentation: hijackJws
  });
  assert.equal(rHijack.status, 409);
  assert.equal((await rHijack.json()).error, "transaction_owned_by_another_account");
});
