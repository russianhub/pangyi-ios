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
      { productId: PRODUCT_ID, bundleId: BUNDLE_ID, transactionId: "tx_x5c_1", environment: "Production" },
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
