/**
 * Round 2 Security Engine: DB Backup Anti-Recurrence & Translation Privacy DLP
 * Pure ESM, zero-dependency, zero-cloud-cost.
 */

export function auditBackupAndWorkflowAntiRecurrence({
  backupScript = '',
  workflowYaml = '',
  wranglerToml = '',
} = {}) {
  const issues = [];

  if (!/\bumask\s+077\b/.test(backupScript)) {
    issues.push('MISSING_UMASK_077');
  }
  if (!/sha256sum|shasum\s+-a\s+256/.test(backupScript)) {
    issues.push('MISSING_BACKUP_SHA256_CHECKSUM');
  }
  if (/upload-artifact/.test(workflowYaml)) {
    // Reject any artifact path referencing unencrypted SQL/DB/dump files
    const pathMatches = workflowYaml.match(/path:\s*[\s\S]*?(?=\n\s*[a-zA-Z0-9_-]+:|\n\s*-|$)/g) || [];
    for (const block of pathMatches) {
      if (/\.(?:sql(?!\.enc)|db|sqlite3?|bak|dump)\b/i.test(block)) {
        issues.push('UNENCRYPTED_DB_ARTIFACT_PATH');
        break;
      }
    }
    if (!/\.sql\.enc/.test(workflowYaml)) {
      issues.push('MISSING_ENCRYPTED_ARTIFACT_PATTERN');
    }
  }

  const cacheEnabledMatches = wranglerToml.match(/TRANSLATE_CACHE_ENABLED\s*=\s*"([^"]+)"/g) || [];
  if (cacheEnabledMatches.length === 0) {
    issues.push('MISSING_TRANSLATE_CACHE_FLAG');
  }
  for (const m of cacheEnabledMatches) {
    if (/"true"/i.test(m)) {
      issues.push('TRANSLATE_CACHE_ENABLED_BY_DEFAULT');
    }
  }

  return {
    ok: issues.length === 0,
    issues,
  };
}

export function luhnCheck(digits = '') {
  const clean = String(digits).replace(/\D/g, '');
  if (clean.length < 13 || clean.length > 19) return false;
  let sum = 0;
  let alt = false;
  for (let i = clean.length - 1; i >= 0; i -= 1) {
    let n = Number(clean[i]);
    if (alt) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alt = !alt;
  }
  return sum % 10 === 0;
}

export function classifyTranslationPrivacyDlp(text = '') {
  const s = String(text ?? '').trim();
  if (!s) return { allowPublicCache: false, reasons: ['EMPTY'] };

  const reasons = [];

  if (/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/i.test(s)) {
    reasons.push('EMAIL');
  }
  if (/\b\+?\d[\d\s\-()]{7,15}\d\b/.test(s)) {
    reasons.push('PHONE_OR_ID_NUMBER');
  }
  // Check potential bank card numbers via Luhn
  const cardCandidates = s.match(/(?:\d[\s-]?){13,19}/g) || [];
  for (const cand of cardCandidates) {
    if (luhnCheck(cand)) {
      reasons.push('BANK_CARD_LUHN');
      break;
    }
  }
  // Russian tax/social identifiers (INN 10/12, SNILS, OGRN 13)
  if (/(?:ИНН|СНИЛС|ОГРН|паспорт)\s*[:№]?\s*\d{6,}/i.test(s)) {
    reasons.push('RU_GOV_ID');
  }
  // Tokens / API keys / secrets
  if (/(?:eyJ[A-Za-z0-9_-]{10,}\.|sk-[A-Za-z0-9]{16,}|ghp_[A-Za-z0-9]{20,}|Bearer\s+\S{12,})/.test(s)) {
    reasons.push('SECRET_OR_TOKEN');
  }
  // Commercial contracts, invoices, quotations (allow bare single-word glossary lookup without digits)
  const isMultiWordOrNumbered = /\s/.test(s) || /\d/.test(s) || /[№#:]/.test(s);
  if (/(?:с\s+НДС|без\s+НДС|коммерческое\s+предложение|身份证|护照)/i.test(s) ||
      (isMultiWordOrNumbered && /(?:договор|инвойс|сч[её]т|报价单|合同|发票)/i.test(s))) {
    reasons.push('PRIVATE_BUSINESS_OR_DOC');
  }
  if (Array.from(s).length > 120) {
    reasons.push('OVER_PUBLIC_CACHE_LENGTH');
  }

  return {
    allowPublicCache: reasons.length === 0,
    reasons,
  };
}
