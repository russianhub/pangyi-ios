/**
 * Round 2 Batch C & D Engine: Deep Russian Phonetics, Assimilation,
 * Preposition Case Governance, Compound Numerals, Abbreviations & Register.
 */

export function applyVowelReductionHint(wordWithStress = '') {
  const raw = String(wordWithStress).trim();
  const hasStress = /\u0301/.test(raw);
  const chars = Array.from(raw);
  const stressIdx = chars.indexOf('\u0301');
  if (!hasStress || stressIdx <= 0) {
    return { word: raw, stressedVowel: null, akanieLikely: false };
  }
  const stressedVowel = chars[stressIdx - 1].toLowerCase();
  const preStressedUnstressedO = /о/i.test(chars.slice(0, stressIdx - 1).join(''));
  return {
    word: raw,
    stressedVowel,
    akanieLikely: preStressedUnstressedO,
  };
}

export function analyzeConsonantAssimilation(word = '') {
  const clean = String(word).toLowerCase().replace(/\u0301/g, '');
  const devoicingEndMap = { б: 'п', в: 'ф', г: 'к', д: 'т', ж: 'ш', з: 'с' };
  const last = clean.slice(-1);
  const wordFinalDevoiced = devoicingEndMap[last] || null;
  const clusterDevoice = /[бвгджз][кпстфхцчшщ]/.test(clean);
  const clusterVoice = /[кпстфхцчшщ][бгдзж]/.test(clean);
  return {
    word: clean,
    wordFinalDevoiced,
    clusterDevoice,
    clusterVoice,
  };
}

export const PREPOSITION_CASE_MAP = {
  без: ['genitive'],
  для: ['genitive'],
  до: ['genitive'],
  из: ['genitive'],
  у: ['genitive'],
  к: ['dative'],
  по: ['dative', 'accusative', 'prepositional'],
  в: ['accusative', 'prepositional'],
  на: ['accusative', 'prepositional'],
  с: ['genitive', 'instrumental'],
  о: ['prepositional', 'accusative'],
  при: ['prepositional'],
  за: ['accusative', 'instrumental'],
  под: ['accusative', 'instrumental'],
};

export function lookupPrepositionCases(prep = '') {
  const key = String(prep).trim().toLowerCase();
  return PREPOSITION_CASE_MAP[key] || [];
}

export const RU_ABBREVIATIONS = {
  'т. д.': 'так далее（等等）',
  'т. п.': 'тому подобное（诸如此类）',
  'и др.': 'и другие（以及其他）',
  'т. е.': 'то есть（也就是说）',
  'напр.': 'например（例如）',
  'г.': 'город / год（城市/年份）',
  'ул.': 'улица（街道）',
  'кв.': 'квартира（公寓/房号）',
  'тел.': 'телефон（电话）',
  'руб.': 'рубль（卢布）',
};

export function expandRussianAbbreviation(abbr = '') {
  const key = String(abbr).trim().toLowerCase();
  return RU_ABBREVIATIONS[key] || null;
}

export function classifyRegisterPair(word = '') {
  const pairs = {
    кушать: { register: 'colloquial', formalAlt: 'есть' },
    маши́на: { register: 'neutral', formalAlt: 'автомоби́ль' },
    пока́: { register: 'informal', formalAlt: 'до свида́ния' },
    приве́т: { register: 'informal', formalAlt: 'здра́вствуйте' },
    щас: { register: 'slang', formalAlt: 'сейча́с' },
  };
  const norm = String(word).trim().toLowerCase();
  const bare = norm.replace(/\u0301/g, '');
  for (const [k, v] of Object.entries(pairs)) {
    if (k.toLowerCase().replace(/\u0301/g, '') === bare) {
      return { word: k, ...v };
    }
  }
  return { word: norm, register: 'neutral', formalAlt: null };
}

export function rankPolysemousSenses(senses = [], preferredDomain = 'general') {
  return [...senses].sort((a, b) => {
    const aDomain = a.domain === preferredDomain ? 1 : 0;
    const bDomain = b.domain === preferredDomain ? 1 : 0;
    if (bDomain !== aDomain) return bDomain - aDomain;
    return (b.frequency ?? 0) - (a.frequency ?? 0);
  });
}
