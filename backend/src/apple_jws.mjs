/**
 * Apple StoreKit 2 JWS (ES256 / x5c) Verification Module
 *
 * Pure Web Crypto + minimal ASN.1/DER parser (zero external dependencies).
 * Compatible with Cloudflare Workers and Node.js 18+ (`globalThis.crypto.subtle`).
 *
 * Security posture: FAIL-CLOSED.
 * - Rejects missing JWS, non-ES256 `alg`, malformed x5c chains, expired certs,
 *   invalid signatures, revoked transactions, and product/bundle/tx mismatches.
 * - Requires pinned root certificate SHA-256 fingerprint(s) via
 *   `env.APPLE_ROOT_CA_SHA256` (comma-separated hex) or explicit test override.
 *   Never silently trusts an arbitrary self-signed x5c chain.
 */

function toHex(bytes) {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

function normalizeHexFingerprint(fp) {
  return String(fp || "").replace(/[:\s-]/g, "").toLowerCase();
}

export async function sha256HexBytes(bytes) {
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return toHex(new Uint8Array(digest));
}

function base64ToBytes(b64) {
  const clean = String(b64 || "").replace(/\s+/g, "");
  const binary = atob(clean);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

function base64UrlToBytes(segment) {
  const s = String(segment || "");
  if (!s) throw new Error("empty_base64url");
  const padded = s.replace(/-/g, "+").replace(/_/g, "/") + "=".repeat((4 - (s.length % 4)) % 4);
  return base64ToBytes(padded);
}

function decodeBase64UrlJson(segment) {
  const bytes = base64UrlToBytes(segment);
  return JSON.parse(new TextDecoder().decode(bytes));
}

// --- Minimal DER / ASN.1 Reader ---

function readDerTlv(bytes, offset = 0) {
  if (offset >= bytes.length) throw new Error("der_unexpected_eof");
  const tag = bytes[offset];
  let cursor = offset + 1;
  if (cursor >= bytes.length) throw new Error("der_length_eof");
  let length = bytes[cursor++];
  if (length & 0x80) {
    const numBytes = length & 0x7f;
    if (numBytes === 0 || numBytes > 4) throw new Error("der_invalid_length");
    if (cursor + numBytes > bytes.length) throw new Error("der_length_truncated");
    length = 0;
    for (let i = 0; i < numBytes; i++) {
      length = (length << 8) | bytes[cursor++];
    }
  }
  const valueStart = cursor;
  const valueEnd = cursor + length;
  if (valueEnd > bytes.length) throw new Error("der_value_truncated");
  return {
    tag,
    start: offset,
    valueStart,
    valueEnd,
    raw: bytes.subarray(offset, valueEnd),
    value: bytes.subarray(valueStart, valueEnd)
  };
}

function readDerChildren(bytes, start, end) {
  const items = [];
  let cursor = start;
  while (cursor < end) {
    const node = readDerTlv(bytes, cursor);
    items.push(node);
    cursor = node.valueEnd;
  }
  return items;
}

function parseAsn1TimeMs(node) {
  const text = new TextDecoder().decode(node.value).trim();
  if (node.tag === 0x17) {
    // UTCTime: YYMMDDHHMMSSZ
    const m = /^(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/.exec(text);
    if (!m) throw new Error("invalid_utctime");
    const yy = Number(m[1]);
    const year = yy >= 50 ? 1900 + yy : 2000 + yy;
    return Date.UTC(year, Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]));
  }
  if (node.tag === 0x18) {
    // GeneralizedTime: YYYYMMDDHHMMSSZ
    const m = /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/.exec(text);
    if (!m) throw new Error("invalid_generalizedtime");
    return Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]));
  }
  throw new Error("unsupported_asn1_time_tag");
}

function derEcdsaSigToP1363(derSig, componentSize = 32) {
  const seq = readDerTlv(derSig, 0);
  if (seq.tag !== 0x30) throw new Error("invalid_ecdsa_sig_seq");
  const parts = readDerChildren(derSig, seq.valueStart, seq.valueEnd);
  if (parts.length !== 2 || parts[0].tag !== 0x02 || parts[1].tag !== 0x02) {
    throw new Error("invalid_ecdsa_sig_parts");
  }
  const toFixed = (intBytes) => {
    let start = 0;
    while (start < intBytes.length - 1 && intBytes[start] === 0) start++;
    const trimmed = intBytes.subarray(start);
    if (trimmed.length > componentSize) throw new Error("ecdsa_int_too_large");
    const out = new Uint8Array(componentSize);
    out.set(trimmed, componentSize - trimmed.length);
    return out;
  };
  const r = toFixed(parts[0].value);
  const s = toFixed(parts[1].value);
  const out = new Uint8Array(componentSize * 2);
  out.set(r, 0);
  out.set(s, componentSize);
  return out;
}

function parseX509Certificate(derBytes) {
  const certSeq = readDerTlv(derBytes, 0);
  if (certSeq.tag !== 0x30) throw new Error("x509_not_sequence");
  const top = readDerChildren(derBytes, certSeq.valueStart, certSeq.valueEnd);
  if (top.length < 3) throw new Error("x509_missing_sections");

  const tbs = top[0];
  const sigBitString = top[2];
  if (tbs.tag !== 0x30 || sigBitString.tag !== 0x03 || sigBitString.value.length < 2) {
    throw new Error("x509_invalid_structure");
  }

  const tbsChildren = readDerChildren(derBytes, tbs.valueStart, tbs.valueEnd);
  let idx = 0;
  // Optional version [0] EXPLICIT
  if (tbsChildren[idx]?.tag === 0xa0) idx++;
  // serialNumber, signature, issuer, validity, subject, subjectPublicKeyInfo
  const validity = tbsChildren[idx + 3];
  const spki = tbsChildren[idx + 5];
  if (!validity || validity.tag !== 0x30 || !spki || spki.tag !== 0x30) {
    throw new Error("x509_missing_validity_or_spki");
  }

  const validityNodes = readDerChildren(derBytes, validity.valueStart, validity.valueEnd);
  if (validityNodes.length < 2) throw new Error("x509_invalid_validity");
  const notBeforeMs = parseAsn1TimeMs(validityNodes[0]);
  const notAfterMs = parseAsn1TimeMs(validityNodes[1]);

  // First byte of BIT STRING is unused bits count (must be 0)
  const signatureDer = sigBitString.value.subarray(1);
  return {
    raw: derBytes,
    tbsRaw: tbs.raw,
    notBeforeMs,
    notAfterMs,
    spkiRaw: spki.raw,
    signatureDer
  };
}

async function importEcdsaP256Spki(spkiRaw) {
  return crypto.subtle.importKey(
    "spki",
    spkiRaw,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"]
  );
}

function resolveTrustedRootPins(env, overridePins) {
  if (Array.isArray(overridePins) && overridePins.length > 0) {
    return new Set(overridePins.map(normalizeHexFingerprint).filter(Boolean));
  }
  const raw = typeof env?.APPLE_ROOT_CA_SHA256 === "string" ? env.APPLE_ROOT_CA_SHA256 : "";
  const pins = raw.split(",").map(normalizeHexFingerprint).filter(Boolean);
  return new Set(pins);
}

/**
 * Verify an Apple StoreKit 2 JWS transaction string.
 *
 * Returns `{ ok: true, claims, jwsSha256, verifiedEnvironment }`
 * or `{ ok: false, status, error }`.
 */
export async function verifyAppleStoreKitJws(jws, options = {}) {
  const {
    expectedProductId,
    expectedBundleId,
    expectedTransactionId,
    env = {},
    trustedPublicKey = null,
    trustedRootSha256s = null,
    nowMs = Date.now()
  } = options;

  if (typeof jws !== "string" || !jws.trim()) {
    return { ok: false, status: 422, error: "missing_jws_representation" };
  }

  const parts = jws.trim().split(".");
  if (parts.length !== 3 || !parts[0] || !parts[1] || !parts[2]) {
    return { ok: false, status: 422, error: "invalid_jws_format" };
  }

  let header;
  let claims;
  try {
    header = decodeBase64UrlJson(parts[0]);
    claims = decodeBase64UrlJson(parts[1]);
  } catch {
    return { ok: false, status: 422, error: "invalid_jws_payload" };
  }

  if (header?.alg !== "ES256") {
    return { ok: false, status: 422, error: "unsupported_jws_alg" };
  }

  let leafKey = trustedPublicKey;
  if (!leafKey) {
    const x5c = header?.x5c;
    if (!Array.isArray(x5c) || x5c.length < 2) {
      return { ok: false, status: 422, error: "missing_jws_x5c_chain" };
    }

    const pinnedRoots = resolveTrustedRootPins(env, trustedRootSha256s);
    if (pinnedRoots.size === 0) {
      return { ok: false, status: 503, error: "apple_root_pin_not_configured" };
    }

    let parsedChain;
    try {
      parsedChain = x5c.map((b64) => parseX509Certificate(base64ToBytes(b64)));
    } catch {
      return { ok: false, status: 422, error: "invalid_jws_x5c_certificate" };
    }

    for (const cert of parsedChain) {
      if (nowMs < cert.notBeforeMs || nowMs > cert.notAfterMs) {
        return { ok: false, status: 401, error: "jws_certificate_expired" };
      }
    }

    // Verify root certificate matches pinned Apple Root CA SHA-256 fingerprint
    const rootCert = parsedChain[parsedChain.length - 1];
    const rootFp = await sha256HexBytes(rootCert.raw);
    if (!pinnedRoots.has(rootFp)) {
      return { ok: false, status: 401, error: "jws_untrusted_root_certificate" };
    }

    // Verify each certificate in the chain is signed by the next certificate
    try {
      for (let i = 0; i < parsedChain.length - 1; i++) {
        const child = parsedChain[i];
        const issuer = parsedChain[i + 1];
        const issuerKey = await importEcdsaP256Spki(issuer.spkiRaw);
        const rawSig = derEcdsaSigToP1363(child.signatureDer, 32);
        const validLink = await crypto.subtle.verify(
          { name: "ECDSA", hash: "SHA-256" },
          issuerKey,
          rawSig,
          child.tbsRaw
        );
        if (!validLink) {
          return { ok: false, status: 401, error: "jws_x5c_chain_verification_failed" };
        }
      }
      leafKey = await importEcdsaP256Spki(parsedChain[0].spkiRaw);
    } catch {
      return { ok: false, status: 401, error: "jws_x5c_chain_verification_failed" };
    }
  }

  // Verify ES256 signature over `${headerB64}.${payloadB64}`
  let signatureValid = false;
  try {
    const sigBytes = base64UrlToBytes(parts[2]);
    if (sigBytes.length !== 64) {
      return { ok: false, status: 401, error: "invalid_jws_signature" };
    }
    const signingInput = new TextEncoder().encode(`${parts[0]}.${parts[1]}`);
    signatureValid = await crypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      leafKey,
      sigBytes,
      signingInput
    );
  } catch {
    return { ok: false, status: 401, error: "invalid_jws_signature" };
  }

  if (!signatureValid) {
    return { ok: false, status: 401, error: "invalid_jws_signature" };
  }

  if (!claims || typeof claims !== "object" || Array.isArray(claims)) {
    return { ok: false, status: 422, error: "invalid_jws_payload" };
  }
  if (typeof claims.productId !== "string" || !claims.productId.trim() || (expectedProductId && claims.productId !== expectedProductId)) {
    return { ok: false, status: 422, error: "jws_product_mismatch" };
  }
  if (typeof claims.bundleId !== "string" || !claims.bundleId.trim() || (expectedBundleId && claims.bundleId !== expectedBundleId)) {
    return { ok: false, status: 422, error: "jws_bundle_mismatch" };
  }

  const parseTxId = (val) => {
    if (typeof val === "string") {
      const t = val.trim();
      return t.length > 0 && t.length <= 128 ? t : null;
    }
    if (typeof val === "number" && Number.isSafeInteger(val) && val > 0) {
      return String(val);
    }
    return null;
  };

  const verifiedTransactionId = parseTxId(claims.transactionId);
  if (!verifiedTransactionId) {
    return { ok: false, status: 422, error: "missing_jws_transaction_id" };
  }
  if (expectedTransactionId && verifiedTransactionId !== String(expectedTransactionId)) {
    return { ok: false, status: 422, error: "jws_transaction_mismatch" };
  }

  const verifiedOriginalTransactionId = parseTxId(claims.originalTransactionId);
  if (!verifiedOriginalTransactionId) {
    return { ok: false, status: 422, error: "missing_jws_original_transaction_id" };
  }

  if (typeof claims.environment !== "string" || !claims.environment.trim()) {
    return { ok: false, status: 422, error: "invalid_jws_environment" };
  }
  const envRaw = claims.environment.trim().toLowerCase();
  let verifiedEnvironment;
  if (envRaw === "production") {
    verifiedEnvironment = "production";
  } else if (envRaw === "sandbox" || envRaw === "xcode") {
    verifiedEnvironment = "sandbox";
  } else {
    return { ok: false, status: 422, error: "invalid_jws_environment" };
  }

  const MIN_APP_STORE_MS = Date.UTC(2008, 0, 1);
  if (
    typeof claims.purchaseDate !== "number" ||
    !Number.isFinite(claims.purchaseDate) ||
    claims.purchaseDate < MIN_APP_STORE_MS ||
    claims.purchaseDate > nowMs + 86400_000
  ) {
    return { ok: false, status: 422, error: "invalid_jws_purchase_date" };
  }

  if (claims.expiresDate !== undefined && claims.expiresDate !== null) {
    if (
      typeof claims.expiresDate !== "number" ||
      !Number.isFinite(claims.expiresDate) ||
      claims.expiresDate <= claims.purchaseDate
    ) {
      return { ok: false, status: 422, error: "invalid_jws_expires_date" };
    }
  }

  if (claims.revocationDate !== undefined && claims.revocationDate !== null) {
    return { ok: false, status: 403, error: "jws_transaction_revoked" };
  }

  const jwsSha256 = await sha256HexBytes(new TextEncoder().encode(jws.trim()));

  return {
    ok: true,
    claims,
    jwsSha256,
    verifiedEnvironment,
    verifiedTransactionId,
    verifiedOriginalTransactionId
  };
}
