/**
 * I03 / G07 — OTA Update & Rollback Security Guard + Passport-First Russian Name Builder.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

const TRUSTED_OTA_ORIGINS = new Set([
  "https://github.com",
  "https://objects.githubusercontent.com",
  "https://pangyi.app",
]);

const EXPECTED_ANDROID_PACKAGE = "app.pangyi.android";
const SHA256_RE = /^[a-f0-9]{64}$/i;

/**
 * I03-01..04: Validate Android OTA feed entry against package name, HTTPS origin,
 * SHA-256 digest, channel isolation (beta never pushed to stable), and anti-downgrade.
 */
export function verifyOtaUpdateCandidate({
  currentVersionCode = 1,
  clientChannel = "stable",
  feed = {},
  expectedPackage = EXPECTED_ANDROID_PACKAGE,
} = {}) {
  const errors = [];
  const pkg = String(feed.packageName || "").trim();
  const verCode = Number(feed.versionCode);
  const feedChannel = String(feed.channel || "stable").trim().toLowerCase();
  const sha256 = String(feed.sha256 || "").trim();
  const rawUrl = String(feed.downloadUrl || "").trim();

  if (pkg !== expectedPackage) errors.push("package_mismatch");
  if (!Number.isInteger(verCode) || verCode <= 0) errors.push("invalid_version_code");
  if (clientChannel === "stable" && feedChannel !== "stable") errors.push("channel_isolation_violation");
  if (!SHA256_RE.test(sha256)) errors.push("invalid_sha256");

  let urlOk = false;
  try {
    const u = new URL(rawUrl);
    urlOk = u.protocol === "https:" && TRUSTED_OTA_ORIGINS.has(u.origin);
  } catch {
    urlOk = false;
  }
  if (!urlOk) errors.push("untrusted_download_url");

  if (errors.length > 0) {
    return { allowed: false, shouldUpdate: false, errors };
  }
  const shouldUpdate = verCode > Number(currentVersionCode);
  return {
    allowed: true,
    shouldUpdate,
    isDowngrade: verCode < Number(currentVersionCode),
    errors: [],
  };
}

/**
 * G07-01..04: Format Russian name from 3 separate inputs (Фамилия / Имя / Отчество),
 * allowing empty patronymic and prioritizing exact passport spelling on export.
 */
export function formatRussianIdentityName({
  lastName = "",
  firstName = "",
  patronymic = "",
  passportSpelling = "",
} = {}) {
  const fam = String(lastName || "").trim();
  const imya = String(firstName || "").trim();
  const otch = String(patronymic || "").trim();
  const passport = String(passportSpelling || "").trim();

  const parts = [fam, imya, otch].filter(Boolean);
  const fullOrder = parts.join(" ");
  return {
    fields: { lastName: fam, firstName: imya, patronymic: otch || null },
    orderHint: "标准俄语证件顺序：Фамилия（姓）→ Имя（名）→ Отчество（父称，无则留空）",
    hasPatronymic: Boolean(otch),
    assembledName: fullOrder,
    exportName: passport || fullOrder,
    usedPassportPreferred: Boolean(passport),
  };
}
