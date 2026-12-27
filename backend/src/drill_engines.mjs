/**
 * Stages 49, 50 & 53 — Offline Specialized Drill Builders
 * Reuses verified docs/morphology-cases.tsv (300 entries).
 * Zero cloud cost, deterministic filtering & scoring.
 */

const ACUTE = "\u0301";

export function parseMorphologyTsv(tsvText) {
  const lines = String(tsvText || "").split(/\r?\n/).filter((l) => l.trim());
  if (lines.length < 2) return [];
  return lines.slice(1).map((line) => {
    const [id, context, form, expectedLemma, expectedAnalysis, expectedStress] = line.split("\t");
    return { id, context, form, expectedLemma, expectedAnalysis, expectedStress };
  });
}

export function buildCaseDrill(entries, limit = 15) {
  const caseRe = /(主格|属格|与格|宾格|工具格|前置格)/;
  return entries
    .filter((e) => caseRe.test(e.expectedAnalysis))
    .slice(0, limit)
    .map((e) => ({
      id: `case_${e.id}`,
      context: e.context,
      targetForm: e.form,
      expectedLemma: e.expectedLemma,
      expectedAnalysis: e.expectedAnalysis,
    }));
}

export function buildVerbDrill(entries, limit = 15) {
  const verbRe = /(现在时|过去时|将来时|命令式|副动词|形动词|不定式|运动动词|反身)/;
  return entries
    .filter((e) => verbRe.test(e.expectedAnalysis))
    .slice(0, limit)
    .map((e) => ({
      id: `verb_${e.id}`,
      context: e.context,
      targetForm: e.form,
      expectedLemma: e.expectedLemma,
      expectedAnalysis: e.expectedAnalysis,
    }));
}

export function buildStressDrill(entries, limit = 15) {
  return entries
    .filter((e) => e.expectedStress && (e.expectedStress.includes(ACUTE) || e.expectedStress.toLowerCase().includes("ё")))
    .slice(0, limit)
    .map((e) => ({
      id: `stress_${e.id}`,
      promptForm: e.form,
      context: e.context,
      expectedStress: e.expectedStress,
      hintAnalysis: e.expectedAnalysis,
    }));
}
