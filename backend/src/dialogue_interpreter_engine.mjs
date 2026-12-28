/**
 * G04 / H04 — Business Negotiation Phrases & Local-Only Two-Speaker Alternate Interpreter Session.
 * Zero external dependencies, zero network calls, zero cloud persistence.
 */

export const BUSINESS_NEGOTIATION_PHRASES = Object.freeze([
  Object.freeze({
    id: "neg-price-01",
    topic: "price",
    zh: "如果订购量超过 500 件，我们可提供阶梯折扣。",
    ru: "При зака́зе бо́лее 500 шту́к мы мо́жем предоста́вить ски́дку от объёма.",
  }),
  Object.freeze({
    id: "neg-lead-01",
    topic: "lead_time",
    zh: "标准交期为收到预付款后 20 个工作日。",
    ru: "Станда́ртный срок поста́вки — 20 рабо́чих дней по́сле получе́ния предопла́ты.",
  }),
  Object.freeze({
    id: "neg-pay-01",
    topic: "payment",
    zh: "建议采用 30% 预付款、70% 发货前结清的方式。",
    ru: "Предлага́ем 30% предопла́ты и 70% пе́ред отгру́зкой.",
  }),
  Object.freeze({
    id: "neg-qual-01",
    topic: "quality",
    zh: "每批货在出厂前都会附带检验报告。",
    ru: "Ка́ждая па́ртия пе́ред отгру́зкой сопровожда́ется отчётом о прове́рке ка́чества.",
  }),
  Object.freeze({
    id: "neg-inco-01",
    topic: "incoterms",
    zh: "请确认本报价采用 FOB 还是 CIF 条款。",
    ru: "Пожа́луйста, подтверди́те, приме́няется ли FOB или CIF.",
  }),
]);

/**
 * H04: Local-only ephemeral bilingual alternate-interpreter session state machine.
 */
export function createInterpreterSession({ initialSpeaker = "zh" } = {}) {
  let activeSpeaker = initialSpeaker === "ru" ? "ru" : "zh";
  const turns = [];

  return {
    getActiveSpeaker() {
      return activeSpeaker;
    },
    swapSpeaker() {
      activeSpeaker = activeSpeaker === "zh" ? "ru" : "zh";
      return activeSpeaker;
    },
    addTurn({ speaker = activeSpeaker, sourceText = "", translatedText = "", timestamp = new Date().toISOString() } = {}) {
      const sp = speaker === "ru" ? "ru" : "zh";
      const src = String(sourceText || "").trim();
      const dst = String(translatedText || "").trim();
      if (!src) return { ok: false, error: "empty_source" };
      const entry = {
        index: turns.length + 1,
        speaker: sp,
        targetLang: sp === "zh" ? "ru" : "zh",
        sourceText: src,
        translatedText: dst,
        timestamp,
      };
      turns.push(entry);
      activeSpeaker = sp === "zh" ? "ru" : "zh";
      return { ok: true, entry };
    },
    undoLast() {
      if (turns.length === 0) return null;
      const removed = turns.pop();
      activeSpeaker = removed.speaker;
      return removed;
    },
    getTurns() {
      return turns.map((t) => ({ ...t }));
    },
    exportText({ maskPii = true } = {}) {
      const lines = turns.map((t) => {
        let s = t.sourceText;
        let d = t.translatedText;
        if (maskPii) {
          const mask = (v) => v
            .replace(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, "[redacted-email]")
            .replace(/\+?\d[\d\s\-()]{6,}\d/g, "[redacted-phone]");
          s = mask(s);
          d = mask(d);
        }
        return `[${t.speaker.toUpperCase()}→${t.targetLang.toUpperCase()}] ${s} => ${d}`;
      });
      return lines.join("\n");
    },
    clearAll() {
      turns.length = 0;
      activeSpeaker = initialSpeaker === "ru" ? "ru" : "zh";
    },
  };
}
