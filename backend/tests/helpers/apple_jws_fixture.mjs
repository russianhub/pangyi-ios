import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { sha256HexBytes } from "../../src/apple_jws.mjs";

function toBase64Url(input) {
  const buf = typeof input === "string" ? Buffer.from(input, "utf8") : Buffer.from(input);
  return buf.toString("base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

let cachedFixturePromise = null;

/**
 * Creates (and caches) a local ES256 X.509 x5c certificate chain (Root CA -> Leaf)
 * for signing test StoreKit 2 JWS payloads without weakening production verification.
 */
export async function getStoreKitTestFixture() {
  if (cachedFixturePromise) return cachedFixturePromise;
  cachedFixturePromise = (async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-jws-fixture-"));
    try {
      const rootKey = path.join(tmpDir, "root.key");
      const rootCert = path.join(tmpDir, "root.pem");
      const rootDer = path.join(tmpDir, "root.der");
      const leafKey = path.join(tmpDir, "leaf.key");
      const leafCsr = path.join(tmpDir, "leaf.csr");
      const leafCert = path.join(tmpDir, "leaf.pem");
      const leafDer = path.join(tmpDir, "leaf.der");

      execFileSync("openssl", ["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", rootKey]);
      execFileSync("openssl", [
        "req", "-x509", "-new", "-key", rootKey, "-sha256", "-days", "2",
        "-subj", "/CN=Pangyi Test Apple Root CA", "-out", rootCert
      ]);
      execFileSync("openssl", ["x509", "-in", rootCert, "-outform", "DER", "-out", rootDer]);

      execFileSync("openssl", ["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", leafKey]);
      execFileSync("openssl", [
        "req", "-new", "-key", leafKey, "-subj", "/CN=Pangyi Test StoreKit Leaf", "-out", leafCsr
      ]);
      execFileSync("openssl", [
        "x509", "-req", "-in", leafCsr, "-CA", rootCert, "-CAkey", rootKey,
        "-CAcreateserial", "-sha256", "-days", "2", "-out", leafCert
      ]);
      execFileSync("openssl", ["x509", "-in", leafCert, "-outform", "DER", "-out", leafDer]);

      const pkcs8Der = execFileSync("openssl", [
        "pkcs8", "-topk8", "-inform", "PEM", "-outform", "DER", "-in", leafKey, "-nocrypt"
      ]);
      const leafPrivateKey = await crypto.subtle.importKey(
        "pkcs8",
        pkcs8Der,
        { name: "ECDSA", namedCurve: "P-256" },
        false,
        ["sign"]
      );

      const rootBytes = fs.readFileSync(rootDer);
      const leafBytes = fs.readFileSync(leafDer);
      const rootPin = await sha256HexBytes(rootBytes);
      const x5c = [leafBytes.toString("base64"), rootBytes.toString("base64")];

      async function signTransaction(claims = {}) {
        const header = { alg: "ES256", x5c };
        const encodedHeader = toBase64Url(JSON.stringify(header));
        const encodedPayload = toBase64Url(JSON.stringify(claims));
        const signingInput = `${encodedHeader}.${encodedPayload}`;
        const sigBuf = await crypto.subtle.sign(
          { name: "ECDSA", hash: "SHA-256" },
          leafPrivateKey,
          new TextEncoder().encode(signingInput)
        );
        return `${signingInput}.${toBase64Url(new Uint8Array(sigBuf))}`;
      }

      return { rootPin, x5c, signTransaction };
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  })();
  return cachedFixturePromise;
}
