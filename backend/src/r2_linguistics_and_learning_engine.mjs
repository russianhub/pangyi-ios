/**
 * Round 2 Linguistics, Adaptive Learning & Incoterms Engine
 * Pure ESM, zero-dependency, zero-cloud-cost.
 */

export function classifyRussianParticipleOrGerund(word = '') {
  const clean = String(word).toLowerCase().replace(/\u0301/g, '').replace(/[^а-яё]/g, '');
  if (!clean) return { kind: 'unknown', tense: null };

  if (/(?:вшись|вши|в)$/.test(clean)) return { kind: 'gerund', tense: 'past' };
  if (/(?:ущ|ющ|ащ|ящ)(?:ий|ая|ее|ие|его|ему|им|ем|ую|ей|их|ими)$/.test(clean)) {
    return { kind: 'participle_active', tense: 'present' };
  }
  if (/(?:вш|ш)(?:ий|ая|ее|ие|его|ему|им|ем|ую|ей|их|ими)$/.test(clean)) {
    return { kind: 'participle_active', tense: 'past' };
  }
  if (/(?:ем|ом|им)(?:ый|ая|ое|ые|ого|ому|ым|ую|ой|ых|ыми)$/.test(clean)) {
    return { kind: 'participle_passive', tense: 'present' };
  }
  if (/(?:енн|нн)(?:ый|ая|ое|ые|ого|ому|ым|ую|ой|ых|ыми)$/.test(clean)) {
    return { kind: 'participle_passive', tense: 'past' };
  }
  if (/(?:а|я)$/.test(clean) && clean.length >= 5) {
    return { kind: 'gerund_candidate', tense: 'present' };
  }
  return { kind: 'other', tense: null };
}

export const FALSE_FRIENDS_CORE = [
  { ru: 'магази́н', wrongZh: '杂志', rightZh: '商店', note: '英语 magazine 在俄语是 журна́л' },
  { ru: 'фами́лия', wrongZh: '家庭', rightZh: '姓氏', note: '家庭是 семья́' },
  { ru: 'бискви́т', wrongZh: '饼干', rightZh: '海绵蛋糕', note: '硬饼干是 пече́нье' },
  { ru: 'арти́ст', wrongZh: '艺术家/画家', rightZh: '演员/艺人', note: '画家是 худо́жник' },
  { ru: 'бато́н', wrongZh: '棍子', rightZh: '长条白面包', note: '面包店常用词' },
  { ru: 'кабине́т', wrongZh: '橱柜', rightZh: '办公室/诊室/书房', note: '橱柜是 шкаф' },
  { ru: 'проду́кты', wrongZh: '工业产品', rightZh: '食品/副食品', note: '工业产品是 проду́кция' },
  { ru: 'интеллиге́нт', wrongZh: '聪明人', rightZh: '知识分子', note: '侧重文化与社会属性' },
];

export function lookupFalseFriend(query = '') {
  const key = String(query).trim().toLowerCase().replace(/\u0301/g, '').replace(/ё/g, 'е');
  return (
    FALSE_FRIENDS_CORE.find(
      (item) => item.ru.toLowerCase().replace(/\u0301/g, '').replace(/ё/g, 'е') === key
    ) || null
  );
}

export function smoothReviewBacklog(dueItems = [], { dailyCap = 30, days = 7 } = {}) {
  const cap = Math.max(1, Number(dailyCap));
  const horizon = Math.max(1, Number(days));
  const sorted = [...dueItems].sort((a, b) => (a.dueDay ?? 0) - (b.dueDay ?? 0));
  const buckets = Array.from({ length: horizon }, (_, idx) => ({ day: idx + 1, items: [] }));
  let overflow = 0;

  for (const item of sorted) {
    const startIdx = Math.max(0, Math.min(horizon - 1, (item.dueDay ?? 1) - 1));
    let placed = false;
    for (let d = startIdx; d < horizon; d += 1) {
      if (buckets[d].items.length < cap) {
        buckets[d].items.push(item);
        placed = true;
        break;
      }
    }
    if (!placed) overflow += 1;
  }

  return { dailyCap: cap, buckets, overflowCount: overflow };
}

export const INCOTERMS_2020 = {
  EXW: { sellerRiskEnd: '卖方工厂交货', buyerHandlesExport: true, freightBy: 'buyer', insuranceBy: 'buyer' },
  FCA: { sellerRiskEnd: '交至指定承运人', buyerHandlesExport: false, freightBy: 'buyer', insuranceBy: 'buyer' },
  FOB: { sellerRiskEnd: '起运港装船越过船舷', buyerHandlesExport: false, freightBy: 'buyer', insuranceBy: 'buyer' },
  CIF: { sellerRiskEnd: '起运港装船完成', buyerHandlesExport: false, freightBy: 'seller', insuranceBy: 'seller' },
  DAP: { sellerRiskEnd: '目的港/地指定地点卸载前', buyerHandlesExport: false, freightBy: 'seller', insuranceBy: 'optional_seller' },
  DDP: { sellerRiskEnd: '目的国完税交货', buyerHandlesExport: false, freightBy: 'seller', insuranceBy: 'optional_seller' },
};

export function lookupIncoterm(code = '') {
  const key = String(code).trim().toUpperCase();
  return INCOTERMS_2020[key] || null;
}
