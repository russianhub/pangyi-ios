/**
 * Stage 57 — Pure Offline Russian Name, Patronymic & Diminutive Engine
 * Zero external dependencies, zero network cost.
 */

const IRREGULAR_PATRONYMICS = {
  илья: { m: "Ильич", f: "Ильинична" },
  никита: { m: "Никитич", f: "Никитична" },
  лука: { m: "Лукич", f: "Лукинична" },
  кузьма: { m: "Кузьмич", f: "Кузьминична" },
  фома: { m: "Фомич", f: "Фоминична" },
  савва: { m: "Саввич", f: "Саввична" },
  лев: { m: "Львович", f: "Львовна" },
  павел: { m: "Павлович", f: "Павловна" },
  пётр: { m: "Петрович", f: "Петровна" },
  петр: { m: "Петрович", f: "Петровна" },
  михаил: { m: "Михайлович", f: "Михайловна" },
  яков: { m: "Яковлевич", f: "Яковлевна" },
  даниил: { m: "Даниилович", f: "Данииловна" },
  гавриил: { m: "Гавриилович", f: "Гаврииловна" },
  дмитрий: { m: "Дмитриевич", f: "Дмитриевна" },
  георгий: { m: "Георгиевич", f: "Георгиевна" },
};

const DIMINUTIVE_MAP = {
  александр: ["Саша", "Шура", "Алик"],
  александра: ["Саша", "Шура"],
  алексей: ["Лёша", "Алёша"],
  анастасия: ["Настя", "Ася"],
  андрей: ["Андрюша"],
  анна: ["Аня", "Нюра"],
  виктор: ["Витя"],
  виктория: ["Вика"],
  владимир: ["Вова", "Володя"],
  дарья: ["Даша"],
  дмитрий: ["Дима", "Митя"],
  евгений: ["Женя"],
  евгения: ["Женя"],
  екатерина: ["Катя"],
  елена: ["Лена"],
  иван: ["Ваня"],
  ирина: ["Ира"],
  мария: ["Маша"],
  михаил: ["Миша"],
  наталья: ["Наташа"],
  николай: ["Коля"],
  ольга: ["Оля"],
  павел: ["Паша"],
  пётр: ["Петя"],
  сергей: ["Серёжа"],
  софия: ["Соня"],
  татьяна: ["Таня"],
  юлия: ["Юля"],
};

function cap(s) {
  const clean = String(s || "").trim();
  if (!clean) return "";
  return clean[0].toUpperCase() + clean.slice(1).toLowerCase();
}

export function buildPatronymic(fatherName, gender = "m") {
  const raw = String(fatherName || "").trim();
  if (!raw) return "";
  const lower = raw.toLowerCase();
  const isFemale = String(gender).toLowerCase() === "f" || String(gender).toLowerCase() === "female";

  if (IRREGULAR_PATRONYMICS[lower]) {
    return isFemale ? IRREGULAR_PATRONYMICS[lower].f : IRREGULAR_PATRONYMICS[lower].m;
  }

  const base = cap(raw);
  if (lower.endsWith("ий")) {
    const stem = base.slice(0, -2);
    return isFemale ? `${stem}ьевна` : `${stem}ьевич`;
  }
  if (lower.endsWith("й")) {
    const stem = base.slice(0, -1);
    return isFemale ? `${stem}евна` : `${stem}евич`;
  }
  if (lower.endsWith("ь")) {
    const stem = base.slice(0, -1);
    return isFemale ? `${stem}евна` : `${stem}евич`;
  }
  if (/[жшчщц]$/.test(lower)) {
    return isFemale ? `${base}евна` : `${base}евич`;
  }
  return isFemale ? `${base}овна` : `${base}ович`;
}

export function getDiminutives(givenName) {
  const key = String(givenName || "").trim().toLowerCase();
  return DIMINUTIVE_MAP[key] ? [...DIMINUTIVE_MAP[key]] : [];
}

export function formatRussianFullName({ lastName = "", firstName = "", fatherName = "", gender = "m", formal = true } = {}) {
  const ln = cap(lastName);
  const fn = cap(firstName);
  const pat = fatherName ? buildPatronymic(fatherName, gender) : "";
  if (formal) {
    return [ln, fn, pat].filter(Boolean).join(" ");
  }
  return [fn, pat].filter(Boolean).join(" ");
}
