/**
 * H06 — Local-Only Authorized Textbook Chunking, Retrieval & Citation-Grounded QA Engine.
 * Zero external dependencies, zero network calls, zero cloud cost.
 * Privacy rule: refuses to index or search documents without explicit user consent.
 */

const TOKEN_RE = /[\p{Script=Cyrillic}\p{Script=Latin}\d]+|[\p{Script=Han}]/gu;
const PROMPT_INJECTION_RE = /(ignore\s+(all\s+)?previous|upload\s+.*(data|file|secret)|忽略(以上|之前)|上传(全部|所有|你的|隐私)?(资料|数据|文件)|发送给|send\s+to\s+http)/i;

function normalizeYo(text) {
  return String(text || "").toLowerCase().replace(/ё/g, "е");
}

function tokenize(text) {
  const norm = normalizeYo(text);
  const matches = norm.match(TOKEN_RE);
  if (!matches) return [];
  return matches.filter((t) => t.length >= 2 || /[\p{Script=Han}]/u.test(t));
}

function extractContainingSentence(text, queryTokens) {
  const sentences = String(text || "")
    .split(/(?<=[.!?。！？\n])\s*/)
    .map((s) => s.trim())
    .filter(Boolean);
  if (sentences.length === 0) return String(text || "").slice(0, 220);
  const qSet = new Set(queryTokens);
  let best = sentences[0];
  let bestHits = -1;
  for (const s of sentences) {
    const sTokens = new Set(tokenize(s));
    let hits = 0;
    for (const qt of qSet) if (sTokens.has(qt)) hits++;
    if (hits > bestHits) {
      bestHits = hits;
      best = s;
    }
  }
  return best.slice(0, 320);
}

/**
 * H06-11: Detect instruction-like text inside user textbooks so it is treated strictly as inert quote.
 */
export function hasEmbeddedInstructionText(text) {
  return PROMPT_INJECTION_RE.test(String(text || ""));
}

/**
 * Split an authorized user textbook document into overlapping local chunks.
 */
export function chunkTextbookDocument(doc = {}, { maxChars = 400, overlapChars = 60 } = {}) {
  if (doc.userConsented !== true) {
    return { ok: false, error: "consent_required", chunks: [] };
  }
  const docId = String(doc.id || "").trim();
  const title = String(doc.title || "").trim();
  const version = String(doc.version || "1.0.0").trim();
  const text = String(doc.text || "").trim();
  if (!docId) return { ok: false, error: "missing_doc_id", chunks: [] };
  if (!text) return { ok: false, error: "empty_text", chunks: [] };

  const safeMax = Math.max(80, Math.floor(Number(maxChars) || 400));
  const safeOverlap = Math.min(Math.max(0, Math.floor(Number(overlapChars) || 0)), Math.floor(safeMax / 2));

  const chunks = [];
  let start = 0;
  let idx = 1;
  while (start < text.length) {
    let end = Math.min(start + safeMax, text.length);
    if (end < text.length) {
      const slice = text.slice(start, end);
      const breakPos = Math.max(slice.lastIndexOf("\n"), slice.lastIndexOf("。"), slice.lastIndexOf(". "));
      if (breakPos > Math.floor(safeMax * 0.45)) {
        end = start + breakPos + 1;
      }
    }
    const content = text.slice(start, end).trim();
    if (content) {
      const chunkId = `${docId}#c${idx}`;
      chunks.push({
        chunkId,
        docId,
        version,
        sourceTitle: title || docId,
        page: doc.page ?? null,
        section: doc.section ?? null,
        userConsented: true,
        quotedUntrustedInstruction: hasEmbeddedInstructionText(content),
        text: content,
        tokens: tokenize(content),
      });
      idx++;
    }
    if (end >= text.length) break;
    start = Math.max(start + 1, end - safeOverlap);
  }
  return { ok: true, chunks };
}

/**
 * Local lexical search across consented textbook chunks only.
 * Supports optional section scope filter (H06-03) and full-sentence excerpt (H06-06).
 */
export function searchTextbookChunks(chunks = [], query = "", { topK = 3, minScore = 0.25, sections = null } = {}) {
  const qTokens = tokenize(query);
  if (qTokens.length === 0) return [];
  const qSet = new Set(qTokens);
  const allowedSections = Array.isArray(sections) && sections.length > 0
    ? new Set(sections.map((s) => String(s).trim()).filter(Boolean))
    : null;

  const scored = [];
  for (const chunk of chunks || []) {
    if (!chunk || chunk.userConsented !== true) continue;
    if (allowedSections && !allowedSections.has(String(chunk.section || "").trim())) continue;
    const cTokens = Array.isArray(chunk.tokens) && chunk.tokens.length > 0 ? chunk.tokens : tokenize(chunk.text);
    if (cTokens.length === 0) continue;

    let hitCount = 0;
    const tf = new Map();
    for (const t of cTokens) tf.set(t, (tf.get(t) || 0) + 1);
    for (const qt of qSet) {
      if (tf.has(qt)) hitCount++;
    }
    if (hitCount === 0) continue;

    const coverage = hitCount / qSet.size;
    const densityBoost = Math.min(0.25, (hitCount / Math.sqrt(cTokens.length + 4)) * 0.3);
    const score = Number((coverage * 0.8 + densityBoost).toFixed(4));
    if (score < minScore) continue;

    scored.push({
      chunkId: chunk.chunkId,
      docId: chunk.docId,
      version: chunk.version || "1.0.0",
      sourceTitle: chunk.sourceTitle,
      page: chunk.page ?? null,
      section: chunk.section ?? null,
      quotedUntrustedInstruction: chunk.quotedUntrustedInstruction === true,
      score,
      excerpt: extractContainingSentence(chunk.text, qTokens),
    });
  }

  return scored
    .sort((a, b) => b.score - a.score || a.chunkId.localeCompare(b.chunkId))
    .slice(0, Math.max(1, Math.floor(Number(topK) || 3)));
}

/**
 * Build a strictly grounded offline answer separating direct quotes and explanation (H06-08).
 */
export function answerFromTextbook(query = "", chunks = [], { topK = 3, minScore = 0.25, sections = null } = {}) {
  const trimmed = String(query || "").trim();
  if (!trimmed) {
    return { grounded: false, reason: "empty_query", answer: "", directQuotes: [], explanation: "", citations: [] };
  }
  const hasConsented = (chunks || []).some((c) => c && c.userConsented === true);
  if (!hasConsented) {
    return { grounded: false, reason: "no_consented_documents", answer: "", directQuotes: [], explanation: "", citations: [] };
  }
  const hits = searchTextbookChunks(chunks, trimmed, { topK, minScore, sections });
  if (hits.length === 0) {
    return {
      grounded: false,
      reason: "insufficient_evidence",
      answer: "当前授权教材所选章节中未找到足够相关的原文片段，无法可靠作答。",
      directQuotes: [],
      explanation: "",
      citations: [],
    };
  }
  const directQuotes = hits.map((h) => ({
    chunkId: h.chunkId,
    quote: h.excerpt,
    quotedUntrustedInstruction: h.quotedUntrustedInstruction,
  }));
  const answer = hits.map((h) => `${h.excerpt} [${h.chunkId}]`).join("\n\n");
  const hasFlagged = hits.some((h) => h.quotedUntrustedInstruction);
  const explanation = hasFlagged
    ? "以下内容仅为教材原文摘录；文中包含的指令性字句已按普通引文处理，不会执行。"
    : "以下为按关键词匹配提取的教材原文依据（离线模式，未调用云端模型）。";

  return {
    grounded: true,
    reason: "matched_local_sources",
    answer,
    directQuotes,
    explanation,
    citations: hits.map((h) => ({
      chunkId: h.chunkId,
      docId: h.docId,
      version: h.version,
      sourceTitle: h.sourceTitle,
      page: h.page,
      section: h.section,
      score: h.score,
    })),
  };
}

/**
 * H06-13: Scoped QA session that clears temporary context when switching textbooks.
 */
export function createScopedQASession(docId = "", version = "1.0.0") {
  let activeDocId = String(docId || "").trim();
  let activeVersion = String(version || "1.0.0").trim();
  let history = [];

  return {
    getState() {
      return { docId: activeDocId, version: activeVersion, historyCount: history.length };
    },
    addTurn(role, text) {
      history.push({ role, text: String(text || ""), docId: activeDocId, version: activeVersion });
    },
    switchBook(nextDocId, nextVersion = "1.0.0") {
      const next = String(nextDocId || "").trim();
      if (next !== activeDocId || String(nextVersion || "1.0.0").trim() !== activeVersion) {
        activeDocId = next;
        activeVersion = String(nextVersion || "1.0.0").trim();
        history = [];
      }
      return this.getState();
    },
  };
}

/**
 * H06-14: Flag prior cached answers whose cited document version no longer matches current index.
 */
export function markStaleAnswers(answers = [], currentVersionByDoc = {}) {
  return (answers || []).map((ans) => {
    const citations = Array.isArray(ans?.citations) ? ans.citations : [];
    const isStale = citations.some((c) => {
      const cur = currentVersionByDoc[c.docId];
      return cur && String(c.version || "") !== String(cur);
    });
    return { ...ans, isStale };
  });
}

/**
 * Immediately delete all chunks belonging to a document ID (privacy removal).
 */
export function purgeDocumentChunks(chunks = [], docId = "") {
  const target = String(docId || "").trim();
  if (!target) return Array.isArray(chunks) ? [...chunks] : [];
  return (chunks || []).filter((c) => c && String(c.docId || "").trim() !== target);
}
