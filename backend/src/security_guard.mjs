/**
 * Pangyi API Security Guard (`PY-HMAC-V1`)
 *
 * Provides:
 * 1. HMAC-SHA256 client request signature verification matching `PangyiRequestSigner.swift`
 *    (with ±300s clock skew window and in-isolate anti-replay nonce cache).
 * 2. Per-IP sliding-window burst rate limiting (stricter on auth routes, generous on study routes).
 * 3. Hardened anti-indexing & copyright HTTP response headers.
 */

const SHARD_A = [0x9E, 0x69, 0xD7, 0xCA, 0x62, 0x39, 0x26, 0xEC];
const SHARD_B = [0x1C, 0xE7, 0xC6, 0x1E, 0xEC, 0x9F, 0x7A, 0x31];
const SHARD_C = [0x4D, 0xA8, 0x2B, 0x75, 0x9E, 0xD3, 0x64, 0x18];
const SHARD_D = [0xF1, 0x82, 0x3E, 0x5B, 0x20, 0x77, 0xC9, 0x4A];

const HKDF_SALT = new TextEncoder().encode("py.api.hmac.v1.salt");
const HKDF_INFO = new TextEncoder().encode("com.pangyi.ios.api.hmac.v1");

const MAX_SKEW_SECONDS = 300;
const NONCE_TTL_MS = MAX_SKEW_SECONDS * 1000;
const MAX_NONCE_CACHE = 4096;

const RATE_WINDOW_MS = 60_000;
const AUTH_RATE_LIMIT = 20;
const GENERAL_RATE_LIMIT = 90;
const MAX_RATE_CACHE = 2048;

const seenNonces = new Map();
const ipRateBuckets = new Map();
let cachedDefaultKeyPromise = null;

let cachedSubtle = null;
async function getSubtle() {
  if (cachedSubtle) return cachedSubtle;
  if (globalThis.crypto?.subtle) {
    cachedSubtle = globalThis.crypto.subtle;
    return cachedSubtle;
  }
  const mod = await import("node:crypto");
  cachedSubtle = mod.webcrypto.subtle;
  return cachedSubtle;
}



function reconstructMasterSeed() {
  const shards = [SHARD_A, SHARD_B, SHARD_C, SHARD_D];
  const out = new Uint8Array(32);
  let pos = 0;
  for (let s = 0; s < shards.length; s++) {
    for (let o = 0; o < shards[s].length; o++) {
      const globalIdx = s * 8 + o;
      const mask = ((globalIdx * 0x5D) & 0xFF) ^ ((0xA7 + s * 0x1F) & 0xFF);
      out[pos++] = shards[s][o] ^ mask;
    }
  }
  return out;
}

function bytesToHex(bytes) {
  let hex = "";
  for (let i = 0; i < bytes.length; i++) {
    hex += bytes[i].toString(16).padStart(2, "0");
  }
  return hex;
}

function hexToBytes(hex) {
  if (typeof hex !== "string" || hex.length % 2 !== 0 || !/^[0-9a-fA-F]+$/.test(hex)) {
    return null;
  }
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function timingSafeEqualHex(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

async function getHmacKey(env) {
  if (env?.API_HMAC_SECRET_HEX) {
    const raw = hexToBytes(env.API_HMAC_SECRET_HEX.trim());
    if (raw && raw.length >= 16) {
      return (await getSubtle()).importKey(
        "raw",
        raw,
        { name: "HMAC", hash: "SHA-256" },
        false,
        ["sign"]
      );
    }
  }
  if (!cachedDefaultKeyPromise) {
    cachedDefaultKeyPromise = (async () => {
      const seed = reconstructMasterSeed();
      const baseKey = await (await getSubtle()).importKey("raw", seed, "HKDF", false, ["deriveBits"]);
      const derivedBits = await (await getSubtle()).deriveBits(
        { name: "HKDF", hash: "SHA-256", salt: HKDF_SALT, info: HKDF_INFO },
        baseKey,
        256
      );
      return (await getSubtle()).importKey(
        "raw",
        derivedBits,
        { name: "HMAC", hash: "SHA-256" },
        false,
        ["sign"]
      );
    })();
  }
  return cachedDefaultKeyPromise;
}

export async function sha256Hex(rawTextOrBytes) {
  const bytes =
    typeof rawTextOrBytes === "string"
      ? new TextEncoder().encode(rawTextOrBytes)
      : rawTextOrBytes instanceof Uint8Array
        ? rawTextOrBytes
        : new Uint8Array(0);
  const digest = await (await getSubtle()).digest("SHA-256", bytes);
  return bytesToHex(new Uint8Array(digest));
}

export async function computeExpectedSignature({ method, pathname, timestamp, nonce, rawBody = "", env = {} }) {
  const bodyHash = await sha256Hex(rawBody);
  const canonical = `${String(method || "GET").toUpperCase()}\n${pathname || "/"}\n${timestamp}\n${nonce}\n${bodyHash}`;
  const key = await getHmacKey(env);
  const sigBuf = await (await getSubtle()).sign("HMAC", key, new TextEncoder().encode(canonical));
  return bytesToHex(new Uint8Array(sigBuf));
}

function pruneMapByExpiry(map, nowMs, maxSize) {
  for (const [k, exp] of map) {
    if (exp <= nowMs) map.delete(k);
  }
  while (map.size > maxSize) {
    const oldestKey = map.keys().next().value;
    if (oldestKey === undefined) break;
    map.delete(oldestKey);
  }
}

export function resetSecurityGuardStateForTests() {
  seenNonces.clear();
  ipRateBuckets.clear();
}

export function checkIpRateLimit(request, pathname, env = {}, nowMs = Date.now()) {
  if (String(env.DISABLE_RATE_LIMIT || "false").toLowerCase() === "true") {
    return { allowed: true };
  }
  const ip =
    request.headers.get("cf-connecting-ip") ||
    request.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ||
    "";
  if (!ip) {
    // Local unit-test Requests without IP headers bypass IP bucketing unless X-Forwarded-For is set.
    return { allowed: true };
  }

  const isAuthRoute =
    pathname.startsWith("/v1/arena/register") ||
    pathname.startsWith("/v1/arena/login") ||
    pathname.startsWith("/v1/auth/");
  const limit = Number(
    isAuthRoute
      ? env.AUTH_RATE_LIMIT_PER_MIN ?? AUTH_RATE_LIMIT
      : env.GENERAL_RATE_LIMIT_PER_MIN ?? GENERAL_RATE_LIMIT
  );
  const bucketKey = `${isAuthRoute ? "auth" : "gen"}:${ip}`;
  const windowStart = nowMs - RATE_WINDOW_MS;

  if (ipRateBuckets.size > MAX_RATE_CACHE) {
    for (const [k, arr] of ipRateBuckets) {
      if (!arr.length || arr[arr.length - 1] <= windowStart) {
        ipRateBuckets.delete(k);
      }
    }
  }

  const hits = (ipRateBuckets.get(bucketKey) || []).filter((ts) => ts > windowStart);
  if (hits.length >= limit) {
    const oldest = hits[0];
    const retryAfterSeconds = Math.max(1, Math.ceil((oldest + RATE_WINDOW_MS - nowMs) / 1000));
    ipRateBuckets.set(bucketKey, hits);
    return { allowed: false, retryAfterSeconds };
  }
  hits.push(nowMs);
  ipRateBuckets.set(bucketKey, hits);
  return { allowed: true };
}

/**
 * Verifies `PY-HMAC-V1` headers when `env.REQUIRE_CLIENT_SIGNATURE === "true"`
 * OR when the client explicitly sends `X-PY-Signature` (validates even in soft mode).
 */
export async function verifyClientSignature(request, pathname, rawBody, env = {}, nowMs = Date.now()) {
  const enforce = String(env.REQUIRE_CLIENT_SIGNATURE || "false").toLowerCase() === "true";
  const providedSig = request.headers.get("x-py-signature");
  const timestamp = request.headers.get("x-py-timestamp");
  const nonce = request.headers.get("x-py-nonce");

  if (!enforce && !providedSig) {
    return { ok: true, mode: "compat" };
  }

  if (!providedSig || !timestamp || !nonce) {
    return { ok: false, status: 401, error: "invalid_client_signature" };
  }

  if (!/^\d{9,12}$/.test(timestamp) || !/^[0-9a-fA-F]{16,64}$/.test(nonce)) {
    return { ok: false, status: 401, error: "invalid_client_signature" };
  }

  const tsSec = Number(timestamp);
  const nowSec = Math.floor(nowMs / 1000);
  if (!Number.isFinite(tsSec) || Math.abs(nowSec - tsSec) > MAX_SKEW_SECONDS) {
    return { ok: false, status: 401, error: "signature_expired" };
  }

  pruneMapByExpiry(seenNonces, nowMs, MAX_NONCE_CACHE);
  const nonceKey = `${timestamp}:${nonce.toLowerCase()}`;
  if (seenNonces.has(nonceKey)) {
    return { ok: false, status: 401, error: "signature_replayed" };
  }

  const expected = await computeExpectedSignature({
    method: request.method,
    pathname,
    timestamp,
    nonce,
    rawBody,
    env
  });

  if (!timingSafeEqualHex(providedSig.toLowerCase(), expected.toLowerCase())) {
    return { ok: false, status: 401, error: "invalid_client_signature" };
  }

  seenNonces.set(nonceKey, nowMs + NONCE_TTL_MS);
  return { ok: true, mode: enforce ? "enforced" : "verified" };
}

export function applySecurityHeaders(response) {
  const headers = new Headers(response.headers);
  headers.set("X-Content-Type-Options", "nosniff");
  headers.set("X-Frame-Options", "DENY");
  headers.set("Referrer-Policy", "no-referrer");
  headers.set("X-Robots-Tag", "noindex, nofollow");
  headers.set("X-Pangyi-Copyright", "(c) 2026 Pangyi Russian. All Rights Reserved.");
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers
  });
}

export function checkRuntimeIntegrityHeader(request, env = {}) {
  const enforce = String(env.BLOCK_TAMPERED_CLIENTS || "false").toLowerCase() === "true";
  const raw = request.headers.get("x-py-integrity") || "";
  if (!enforce) return { ok: true };
  if (raw.includes("state=flagged")) {
    return { ok: false, status: 403, error: "client_integrity_failed" };
  }
  return { ok: true };
}

export async function issueAttestationChallenge(nowMs = Date.now()) {
  const bytes = new Uint8Array(32);
  if (globalThis.crypto?.getRandomValues) {
    globalThis.crypto.getRandomValues(bytes);
  } else {
    const mod = await import("node:crypto");
    mod.webcrypto.getRandomValues(bytes);
  }
  const challenge = bytesToHex(bytes);
  const ttlSec = 180;
  return {
    challenge,
    serverTime: Math.floor(nowMs / 1000),
    expiresAt: Math.floor(nowMs / 1000) + ttlSec,
    ttlSeconds: ttlSec
  };
}
