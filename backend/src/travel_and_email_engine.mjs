/**
 * G01 / G03 / G08 — Travel Offline Signs & Scenarios, Structured Business Email Composer & Contract Header Extractor.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

export const TRAVEL_OFFLINE_SCENARIOS = Object.freeze([
  Object.freeze({
    id: "travel-airport",
    category: "airport",
    titleZh: "机场与登机",
    signs: [
      { ru: "ВХОД", zh: "入口" },
      { ru: "ВЫ́ХОД", zh: "出口 / 登机口" },
      { ru: "ПОСА́ДКА", zh: "登机" },
    ],
  }),
  Object.freeze({
    id: "travel-rail",
    category: "rail",
    titleZh: "铁路与地铁",
    signs: [
      { ru: "ВОКЗА́Л", zh: "火车站" },
      { ru: "ПЕРЕХО́Д", zh: "换乘通道 / 地下通道" },
      { ru: "КА́ССА", zh: "售票处" },
    ],
  }),
  Object.freeze({
    id: "travel-hotel",
    category: "hotel",
    titleZh: "酒店入住",
    signs: [
      { ru: "РЕГИСТРА́ЦИЯ", zh: "前台登记" },
      { ru: "НО́МЕР", zh: "房间号" },
    ],
  }),
  Object.freeze({
    id: "travel-dining",
    category: "dining",
    titleZh: "餐饮点单",
    signs: [
      { ru: "МЕНЮ́", zh: "菜单" },
      { ru: "СЧЁТ", zh: "账单" },
    ],
  }),
]);

/**
 * G01: Compose structured business email with separated subject, greeting, body, signoff & term checks.
 */
export function composeStructuredTradeEmail({
  subject = "",
  greeting = "",
  body = "",
  signoff = "",
  deliveryTerm = "",
} = {}) {
  const errors = [];
  const s = String(subject || "").trim();
  const g = String(greeting || "").trim();
  const b = String(body || "").trim();
  const so = String(signoff || "").trim();
  if (!s) errors.push("missing_subject");
  if (!b) errors.push("missing_body");
  if (errors.length > 0) return { ok: false, errors, text: "" };

  const warnings = [];
  if (deliveryTerm && !b.includes(deliveryTerm)) {
    warnings.push("delivery_condition_not_referenced_in_body");
  }
  const hasLeadTimeTerm = /срок\s+поставки/i.test(b);
  const sections = [
    `Subject: ${s}`,
    "",
    g || "Уважаемые коллеги,",
    "",
    b,
    "",
    so || "С уважением,",
  ];
  return {
    ok: true,
    warnings,
    hasLeadTimeTerm,
    text: sections.join("\n"),
  };
}

/**
 * G03: Require offline consent and pin contract number & sign date at top of comparison view.
 */
export function extractContractHeaderPinned(rawText = "", { userConsented = false } = {}) {
  if (userConsented !== true) {
    return { ok: false, error: "contract_consent_required" };
  }
  const text = String(rawText || "");
  const numMatch = /(?:Договор|Контракт|Contract)\s*№?\s*([A-Z0-9\-/]+)/i.exec(text);
  const dateMatch = /(\d{2}\.\d{2}\.\d{4}|\d{4}-\d{2}-\d{2})/.exec(text);
  return {
    ok: true,
    offlineOnly: true,
    contractNumber: numMatch ? numMatch[1] : null,
    signedDate: dateMatch ? dateMatch[1] : null,
  };
}
