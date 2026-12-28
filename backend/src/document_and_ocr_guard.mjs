/**
 * H01 / H02 / H03 / H07 — Local Document Magic-Byte Guard, OCR Text Cleaner,
 * Subtitle Consent/Overlap Guard & Domain Glossary Importer.
 * Zero external dependencies, zero network calls, zero cloud cost.
 */

const PDF_MAGIC = [0x25, 0x50, 0x44, 0x46, 0x2d]; // %PDF-
const ZIP_MAGIC = [0x50, 0x4b, 0x03, 0x04];       // PK.. (DOCX is OOXML zip)

/**
 * H02-01/02: Verify authorized PDF/DOCX file header magic bytes match declared extension.
 */
export function validateLocalDocumentHeader({
  fileName = "",
  headerBytes = [],
  sizeBytes = 0,
  userConsented = false,
  maxBytes = 25 * 1024 * 1024,
} = {}) {
  const errors = [];
  if (userConsented !== true) errors.push("consent_required");
  const lower = String(fileName || "").trim().toLowerCase();
  const ext = lower.endsWith(".pdf") ? "pdf" : lower.endsWith(".docx") ? "docx" : "unsupported";
  if (ext === "unsupported") errors.push("unsupported_extension");
  if (!Number.isFinite(sizeBytes) || sizeBytes <= 0) errors.push("empty_file");
  if (sizeBytes > maxBytes) errors.push("file_too_large");

  const bytes = Array.from(headerBytes || []);
  const startsWith = (magic) => magic.every((b, i) => bytes[i] === b);
  if (ext === "pdf" && !startsWith(PDF_MAGIC)) errors.push("magic_mismatch_pdf");
  if (ext === "docx" && !startsWith(ZIP_MAGIC)) errors.push("magic_mismatch_docx");

  return { ok: errors.length === 0, ext, errors };
}

/**
 * H01: Clean local OCR output (join hyphenated line breaks, collapse excess spaces, optional PII redaction).
 */
export function cleanLocalOcrText(rawText = "", { redactPii = false } = {}) {
  let out = String(rawText || "")
    .replace(/\r\n/g, "\n")
    .replace(/([А-Яа-яЁёA-Za-z])-\n([А-Яа-яЁёA-Za-z])/g, "$1$2")
    .replace(/[ \t]+/g, " ")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
  if (redactPii) {
    out = out
      .replace(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, "[redacted-email]")
      .replace(/\+?\d[\d\s\-()]{6,}\d/g, "[redacted-phone]");
  }
  return out;
}

/**
 * H03: Verify media processing consent and normalize overlapping subtitle cue timings locally.
 */
export function sanitizeSubtitleTimeline(cues = [], { userConsented = false } = {}) {
  if (userConsented !== true) {
    return { ok: false, error: "media_consent_required", cues: [] };
  }
  const sorted = [...(cues || [])]
    .filter((c) => c && Number.isFinite(c.startMs) && Number.isFinite(c.endMs) && c.endMs > c.startMs)
    .sort((a, b) => a.startMs - b.startMs);

  let overlapFixed = 0;
  const fixed = [];
  for (const cue of sorted) {
    const copy = { ...cue, text: String(cue.text || "").trim() };
    if (!copy.text) continue;
    if (fixed.length > 0 && copy.startMs < fixed[fixed.length - 1].endMs) {
      copy.startMs = fixed[fixed.length - 1].endMs;
      if (copy.endMs <= copy.startMs) copy.endMs = copy.startMs + 200;
      overlapFixed++;
    }
    fixed.push(copy);
  }
  return { ok: true, overlapFixed, cues: fixed };
}

/**
 * H07: Import UTF-8 domain glossary with preferred translation, forbidden translation & example validation.
 */
export function importDomainGlossaryUtf8(rawText = "") {
  const cleaned = String(rawText || "").replace(/^\uFEFF/, "").trim();
  if (!cleaned) return { ok: false, error: "empty_glossary", terms: [] };
  const lines = cleaned.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
  if (lines.length < 2) return { ok: false, error: "missing_rows", terms: [] };

  const sep = lines[0].includes("\t") ? "\t" : ",";
  const headers = lines[0].split(sep).map((h) => h.trim().toLowerCase());
  const ruIdx = headers.findIndex((h) => ["ru", "term", "术语"].includes(h));
  const prefIdx = headers.findIndex((h) => ["preferred", "首选译法", "zh"].includes(h));
  const forbIdx = headers.findIndex((h) => ["forbidden", "禁用译法"].includes(h));
  const exIdx = headers.findIndex((h) => ["example", "例句"].includes(h));
  if (ruIdx < 0 || prefIdx < 0) return { ok: false, error: "missing_required_headers", terms: [] };

  const terms = [];
  const conflicts = [];
  for (let i = 1; i < lines.length; i++) {
    const cols = lines[i].split(sep).map((c) => c.trim());
    const term = cols[ruIdx] || "";
    const preferred = cols[prefIdx] || "";
    const forbidden = forbIdx >= 0 ? (cols[forbIdx] || "").split("|").map((s) => s.trim()).filter(Boolean) : [];
    const example = exIdx >= 0 ? (cols[exIdx] || "") : "";
    if (!term || !preferred) continue;
    if (forbidden.includes(preferred)) {
      conflicts.push({ line: i + 1, term, reason: "preferred_in_forbidden" });
      continue;
    }
    terms.push({ term, preferred, forbidden, example });
  }
  return { ok: true, terms, conflicts };
}
