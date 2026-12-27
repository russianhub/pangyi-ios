/**
 * Batch G (G01 / G02 / G03) — Exact Decimal Business Quote, Contract Scanner & PII Masker
 * Zero external dependencies, zero floating-point drift, never sums mixed currencies.
 */

export function parseRussianDecimalToCents(raw) {
  const s = String(raw ?? "")
    .trim()
    .replace(/[\s\u00a0]/g, "")
    .replace(",", ".");
  if (!/^-?\d+(?:\.\d{1,2})?$/.test(s)) {
    throw new RangeError(`invalid_decimal:${raw}`);
  }
  const negative = s.startsWith("-");
  const clean = negative ? s.slice(1) : s;
  const [whole, frac = ""] = clean.split(".");
  const cents = Number(whole) * 100 + Number(frac.padEnd(2, "0"));
  return negative ? -cents : cents;
}

function formatCents(cents) {
  const sign = cents < 0 ? "-" : "";
  const abs = Math.abs(cents);
  const whole = Math.floor(abs / 100);
  const frac = String(abs % 100).padStart(2, "0");
  return frac === "00" ? `${sign}${whole}` : `${sign}${whole}.${frac}`;
}

/**
 * G02: Verify quote line subtotals with integer-cent arithmetic, grouped strictly by currency.
 */
export function computeQuoteTotals(lines = []) {
  const totalsByCurrencyCents = {};
  const verifiedLines = [];
  const missingCurrencyLines = [];
  const mismatches = [];

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i] || {};
    const qty = Number(line.qty);
    if (!Number.isFinite(qty) || qty < 0) throw new RangeError(`invalid_qty_at_line_${i + 1}`);
    const unitCents = parseRussianDecimalToCents(line.unitPrice);
    const calcCents = Math.round(qty * unitCents);
    const currency = String(line.currency || "").trim().toUpperCase();

    if (!currency) {
      missingCurrencyLines.push(i + 1);
    } else {
      totalsByCurrencyCents[currency] = (totalsByCurrencyCents[currency] || 0) + calcCents;
    }

    let deltaCents = 0;
    if (line.statedSubtotal !== undefined && line.statedSubtotal !== null && String(line.statedSubtotal).trim() !== "") {
      const statedCents = parseRussianDecimalToCents(line.statedSubtotal);
      deltaCents = calcCents - statedCents;
      if (deltaCents !== 0) {
        mismatches.push({ line: i + 1, calculated: formatCents(calcCents), stated: formatCents(statedCents), delta: formatCents(deltaCents) });
      }
    }

    verifiedLines.push({
      line: i + 1,
      sku: String(line.sku || ""),
      qty,
      unitPrice: formatCents(unitCents),
      currency: currency || null,
      subtotal: formatCents(calcCents),
      delta: formatCents(deltaCents),
    });
  }

  const totalsByCurrency = {};
  for (const [cur, cents] of Object.entries(totalsByCurrencyCents)) {
    totalsByCurrency[cur] = formatCents(cents);
  }

  return {
    lines: verifiedLines,
    totalsByCurrency,
    missingCurrencyLines,
    mismatches,
    mixedCurrencies: Object.keys(totalsByCurrency).length > 1,
  };
}

/**
 * G01-11: Mask emails and phone numbers locally before preview/translation.
 */
export function maskEmailAndPhone(text) {
  return String(text || "")
    .replace(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, "[EMAIL]")
    .replace(/(?:\+?\d[\d\s\-()]{6,}\d)/g, "[PHONE]");
}

/**
 * G03-06/07/08: Detect workday vs calendar day phrasing & numeric day mismatches in bilingual clauses.
 */
export function scanContractDateConflicts(clauses = []) {
  const findings = [];
  for (const cl of clauses) {
    if (!cl || typeof cl !== "object") continue;
    const ru = String(cl.ru || "");
    const zh = String(cl.zh || "");
    const ruDays = (ru.match(/(\d+)\s*(?:рабоч|календарн)?[а-яё]*\s*дн/gi) || []).map((m) => parseInt(m, 10));
    const zhDays = (zh.match(/(\d+)\s*(?:个?工作日|个?自然日|日|天)/g) || []).map((m) => parseInt(m, 10));

    if (ruDays.length && zhDays.length && ruDays[0] !== zhDays[0]) {
      findings.push({
        clauseId: String(cl.id || ""),
        kind: "day_count_mismatch",
        ruValue: ruDays[0],
        zhValue: zhDays[0],
        detailZh: `俄文写明 ${ruDays[0]} 天，中文写明 ${zhDays[0]} 天，请核对原文条款。`,
      });
    }
    if (/рабочих\s+дн/i.test(ru) && !/工作日/.test(zh)) {
      findings.push({
        clauseId: String(cl.id || ""),
        kind: "workday_calendar_ambiguity",
        detailZh: "俄文注明工作日（рабочих дней），中文未明确标注工作日。",
      });
    }
  }
  return findings;
}
