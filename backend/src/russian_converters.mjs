/**
 * Stage 58 — Pure Offline Russian Number, Currency Amount, Date & Address Converters
 * Zero external dependencies, zero network cost.
 */

const ONES_M = ["", "один", "два", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять"];
const ONES_F = ["", "одна", "две", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять"];
const TEENS = [
  "десять", "одиннадцать", "двенадцать", "тринадцать", "четырнадцать",
  "пятнадцать", "шестнадцать", "семнадцать", "восемнадцать", "девятнадцать"
];
const TENS = ["", "", "двадцать", "тридцать", "сорок", "пятьдесят", "шестьдесят", "семьдесят", "восемьдесят", "девяносто"];
const HUNDREDS = ["", "сто", "двести", "триста", "четыреста", "пятьсот", "шестьсот", "семьсот", "восемьсот", "девятьсот"];

const MONTHS_GEN = [
  "января", "февраля", "марта", "апреля", "мая", "июня",
  "июля", "августа", "сентября", "октября", "ноября", "декабря"
];

const CURRENCIES = {
  RUB: {
    major: ["рубль", "рубля", "рублей"],
    majorGender: "m",
    minor: ["копейка", "копейки", "копеек"],
    minorGender: "f"
  },
  CNY: {
    major: ["юань", "юаня", "юаней"],
    majorGender: "m",
    minor: ["фэнь", "фэня", "фэней"],
    minorGender: "m"
  },
  USD: {
    major: ["доллар", "доллара", "долларов"],
    majorGender: "m",
    minor: ["цент", "цента", "центов"],
    minorGender: "m"
  }
};

export function pickRussianPlural(n, [one, few, many]) {
  const abs = Math.abs(Math.floor(n)) % 100;
  const last = abs % 10;
  if (abs >= 11 && abs <= 19) return many;
  if (last === 1) return one;
  if (last >= 2 && last <= 4) return few;
  return many;
}

function triadToWords(num, gender = "m") {
  const h = Math.floor(num / 100);
  const rem = num % 100;
  const t = Math.floor(rem / 10);
  const o = rem % 10;
  const parts = [];
  if (h > 0) parts.push(HUNDREDS[h]);
  if (rem >= 10 && rem <= 19) {
    parts.push(TEENS[rem - 10]);
  } else {
    if (t > 1) parts.push(TENS[t]);
    if (o > 0) parts.push(gender === "f" ? ONES_F[o] : ONES_M[o]);
  }
  return parts.join(" ");
}

export function numberToRussianWords(value, gender = "m") {
  const n = Math.floor(Number(value));
  if (!Number.isFinite(n) || n < 0 || n > 999_999_999) {
    throw new RangeError("supported_range_0_to_999999999");
  }
  if (n === 0) return "ноль";

  const millions = Math.floor(n / 1_000_000);
  const thousands = Math.floor((n % 1_000_000) / 1000);
  const units = n % 1000;
  const parts = [];

  if (millions > 0) {
    parts.push(triadToWords(millions, "m"));
    parts.push(pickRussianPlural(millions, ["миллион", "миллиона", "миллионов"]));
  }
  if (thousands > 0) {
    parts.push(triadToWords(thousands, "f"));
    parts.push(pickRussianPlural(thousands, ["тысяча", "тысячи", "тысяч"]));
  }
  if (units > 0) {
    parts.push(triadToWords(units, gender));
  }
  return parts.join(" ");
}

export function formatRussianAmount(amount, currencyCode = "RUB") {
  const num = Number(amount);
  if (!Number.isFinite(num) || num < 0) throw new RangeError("invalid_amount");
  const code = String(currencyCode || "RUB").toUpperCase();
  const cfg = CURRENCIES[code];
  if (!cfg) throw new Error(`unsupported_currency:${code}`);

  const totalMinor = Math.round(num * 100);
  const major = Math.floor(totalMinor / 100);
  const minor = totalMinor % 100;

  const majorWords = numberToRussianWords(major, cfg.majorGender);
  const majorUnit = pickRussianPlural(major, cfg.major);
  const minorStr = String(minor).padStart(2, "0");
  const minorUnit = pickRussianPlural(minor, cfg.minor);

  return `${majorWords} ${majorUnit} ${minorStr} ${minorUnit}`;
}

export function formatRussianDate(isoDate) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(isoDate || "").trim());
  if (!m) throw new Error("invalid_iso_date");
  const year = Number(m[1]);
  const month = Number(m[2]);
  const day = Number(m[3]);
  if (month < 1 || month > 12 || day < 1 || day > 31) throw new RangeError("date_out_of_range");
  return `${day} ${MONTHS_GEN[month - 1]} ${year} г.`;
}

export function normalizeRussianAddress(raw) {
  const text = String(raw || "").trim().replace(/\s+/g, " ");
  if (!text) return { normalized: "", postalCode: null };
  const postalMatch = /\b(\d{6})\b/.exec(text);
  const normalized = text
    .replace(/(^|[\s,])(г|ул|д|кв|обл)\s+/gi, "$1$2. ")
    .replace(/\s*,\s*/g, ", ");
  return {
    normalized,
    postalCode: postalMatch ? postalMatch[1] : null
  };
}
