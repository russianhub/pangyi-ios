/**
 * I05 — Official Portal & Deep-Link Security Guard.
 * Zero external dependencies, zero network calls.
 * Enforces HTTPS allowlists, strips disallowed query params, and blocks tokens/user text in URLs.
 */

const ALLOWED_ORIGINS = new Set([
  "https://pangyi.app",
  "https://github.com",
]);

const ALLOWED_QUERY_KEYS = new Set(["ref", "resource_id", "lang", "tab", "version"]);

const FORBIDDEN_SECRET_KEYS = new Set([
  "token", "access_token", "refresh_token", "jwt", "auth", "authorization",
  "password", "secret", "text", "source", "sourcetext", "translation",
  "translatedtext", "essay", "note", "notes", "email", "phone", "session"
]);

const SHA256_RE = /^[a-f0-9]{64}$/i;

export const APPROVED_PORTAL_CHANNELS = Object.freeze([
  Object.freeze({ id: "pangyi-ios", label: "旁译 iOS", channel: "test", note: "测试包与正式上架版本需分开标注" }),
  Object.freeze({ id: "pangyi-android", label: "旁译 Android", channel: "release", note: "正式版本与 SHA-256 校验同步展示" }),
]);

/**
 * I05-11 / I05-12 / I05-13: Validate an outbound or return deep-link URL.
 * Rejects non-HTTPS external origins, tokens, and user text in query/hash.
 */
export function validatePortalRedirectUrl(rawUrl, { fallbackUrl = "https://pangyi.app/" } = {}) {
  const input = String(rawUrl || "").trim();
  if (!input) {
    return { allowed: false, reason: "empty_url", fallbackUrl };
  }
  let parsed;
  try {
    parsed = input.startsWith("/") ? new URL(input, "https://pangyi.app") : new URL(input);
  } catch {
    return { allowed: false, reason: "invalid_url", fallbackUrl };
  }
  if (parsed.protocol !== "https:") {
    return { allowed: false, reason: "insecure_protocol", fallbackUrl };
  }
  if (!ALLOWED_ORIGINS.has(parsed.origin)) {
    return { allowed: false, reason: "origin_not_allowed", fallbackUrl };
  }

  for (const [k] of parsed.searchParams.entries()) {
    if (FORBIDDEN_SECRET_KEYS.has(k.toLowerCase())) {
      return { allowed: false, reason: `forbidden_param:${k.toLowerCase()}`, fallbackUrl };
    }
  }
  if (parsed.hash) {
    const hashLower = parsed.hash.toLowerCase();
    for (const bad of FORBIDDEN_SECRET_KEYS) {
      if (hashLower.includes(`${bad}=`)) {
        return { allowed: false, reason: `forbidden_hash_param:${bad}`, fallbackUrl };
      }
    }
  }

  const sanitizedParams = new URLSearchParams();
  for (const [k, v] of parsed.searchParams.entries()) {
    if (ALLOWED_QUERY_KEYS.has(k.toLowerCase())) {
      sanitizedParams.set(k.toLowerCase(), String(v).slice(0, 64));
    }
  }
  const cleanUrl = `${parsed.origin}${parsed.pathname}${sanitizedParams.toString() ? `?${sanitizedParams.toString()}` : ""}`;
  return { allowed: true, reason: "ok", url: cleanUrl };
}

/**
 * I05-02 / I05-03 / I05-04: Validate download metadata before displaying on portal.
 */
export function verifyReleaseDescriptor(desc = {}) {
  const errors = [];
  const platform = String(desc.platform || "").trim().toLowerCase();
  const channel = String(desc.channel || "").trim().toLowerCase();
  const version = String(desc.version || "").trim();
  const sha256 = String(desc.sha256 || "").trim();
  const urlCheck = validatePortalRedirectUrl(desc.downloadUrl || "");

  if (platform !== "ios" && platform !== "android") errors.push("invalid_platform");
  if (channel !== "test" && channel !== "release") errors.push("invalid_channel");
  if (!/^v?\d+\.\d+\.\d+$/.test(version)) errors.push("invalid_version");
  if (!SHA256_RE.test(sha256)) errors.push("invalid_sha256");
  if (!urlCheck.allowed) errors.push(`invalid_download_url:${urlCheck.reason}`);

  return { valid: errors.length === 0, errors };
}
