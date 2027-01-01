import { normalizeRussian, foldYo, rankCandidatesWithContext } from "./disambiguator.mjs";
import { isCloudAccountRoute, handleCloudAccountRoute } from "./cloud_account.mjs";
import { handleAuthAndArenaRequest } from "./auth_arena.mjs";
import { handleBillingRequest, checkAndConsumeUserTranslateQuota } from "./billing.mjs";
import { classifyTranslationPrivacyDlp } from "./r2_backup_and_privacy_guard.mjs";
import {
  checkIpRateLimit,
  verifyClientSignature,
  checkRuntimeIntegrityHeader,
  issueAttestationChallenge,
  applySecurityHeaders,
  sha256Hex
} from "./security_guard.mjs";

import grammar from "../data/grammar.json" with { type: "json" };
import wordbooks from "../data/wordbooks.json" with { type: "json" };
import alphabet from "../data/russian-alphabet.json" with { type: "json" };
import morphology from "../data/morphology-course.json" with { type: "json" };
import listening from "../data/listening-course.json" with { type: "json" };
import reading from "../data/reading-articles.json" with { type: "json" };
import speaking from "../data/speaking-course.json" with { type: "json" };
import exams from "../data/exams-course.json" with { type: "json" };
import lexicon from "../data/lexicon-extensions.json" with { type: "json" };
import assist from "../data/assist-course.json" with { type: "json" };
import resources from "../data/resources-samples.json" with { type: "json" };

const MAX_BODY_BYTES = 8192;
const MAX_QUERY_SCALARS = 120;
const MAX_CONTEXT_SCALARS = 500;
const MAX_TRANSLATE_SCALARS = 300;
const DAILY_LIMITS = { lookup: 5000, translate: 300 };
const DEFAULT_TRANSLATE_TIMEOUT_MS = 15_000;
const MAX_MEMORY_TRANSLATION_CACHE = 512;
const MAX_CACHE_PHRASE_SCALARS = 40;
const DEFAULT_CACHE_TTL_DAYS = 7;
const MAX_DB_TRANSLATION_CACHE_ROWS = 5000;

const PRIVATE_CACHE_PATTERNS = [
  /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i, // email
  /(?:https?:\/\/|www\.)/i, // URL
  /\d{5,}/, // phone, ID, passport, card, order numbers, large numeric identifiers
  /(?:合同|协议|违约|身份证|护照|签证|银行卡|卡号|账户|账号|密码|验证码|电话|手机|住址|地址|汇款|转账|发票|报价单|税号|营业执照)/,
  /(?:договор|контракт|паспорт|снилс|инн|огрн|парол|счет|счёт|карта|телефон|адрес|перевод денег|код подтверждения)/i,
  /(?:password|passport|contract|agreement|invoice|secret|token|bearer|api[_-]?key)/i
];

function getTranslationCacheTtlMs(env) {
  const raw = Number(env?.TRANSLATE_CACHE_TTL_DAYS);
  const days = Number.isFinite(raw) && raw >= 1 ? Math.min(30, Math.floor(raw)) : DEFAULT_CACHE_TTL_DAYS;
  return days * 86400_000;
}

function getTranslationCacheMaxRows(env) {
  const raw = Number(env?.TRANSLATE_CACHE_MAX_ROWS);
  return Number.isFinite(raw) && raw >= 1 ? Math.min(50_000, Math.floor(raw)) : MAX_DB_TRANSLATION_CACHE_ROWS;
}

export function isSafeForPublicTranslationCache(sourceText, translatedText = "") {
  if (typeof sourceText !== "string") return false;
  const s = sourceText.trim();
  if (!s || Array.from(s).length > MAX_CACHE_PHRASE_SCALARS) return false;
  if (/[\r\n]/.test(s)) return false;
  for (const re of PRIVATE_CACHE_PATTERNS) {
    if (re.test(s)) return false;
  }
  if (!classifyTranslationPrivacyDlp(s).allowPublicCache) return false;
  if (typeof translatedText === "string" && translatedText.trim()) {
    const t = translatedText.trim();
    if (Array.from(t).length > MAX_CACHE_PHRASE_SCALARS * 3) return false;
    if (/[\r\n]/.test(t)) return false;
    for (const re of PRIVATE_CACHE_PATTERNS) {
      if (re.test(t)) return false;
    }
    if (!classifyTranslationPrivacyDlp(t).allowPublicCache) return false;
  }
  return true;
}

function getMemoryTranslationCache(env) {
  if (!env._memoryTranslationCache) {
    env._memoryTranslationCache = new Map();
  }
  return env._memoryTranslationCache;
}

function setMemoryTranslationCache(cache, key, value, expiresAtMs = Date.now() + DEFAULT_CACHE_TTL_DAYS * 86400_000) {
  if (cache.has(key)) cache.delete(key);
  cache.set(key, { value, expiresAtMs });
  while (cache.size > MAX_MEMORY_TRANSLATION_CACHE) {
    const oldest = cache.keys().next().value;
    if (oldest === undefined) break;
    cache.delete(oldest);
  }
}

export const APPROVED_PUBLIC_PHRASE_IDS = new Set([
  "greet_hello",
  "greet_thanks",
  "greet_sorry",
  "travel_station",
  "travel_airport",
  "travel_check_in",
  "trade_delivery_term",
  "trade_invoice_request",
  "campus_dorm_repair",
  "museum_audio_guide",
]);

export function purgeMemoryTranslationCache(env) {
  const mem = getMemoryTranslationCache(env);
  if (mem && typeof mem.clear === "function") {
    mem.clear();
  }
}

export async function buildVersionedTranslationCacheKey({
  source,
  target,
  text,
  publicPhraseId = "",
  contentVersion = "2026.1",
}) {
  const scope = publicPhraseId ? `phrase:${publicPhraseId}` : `text:${text}`;
  return sha256Hex(`v2|${contentVersion}|${source}|${target}|${scope}`);
}

async function readTranslationCache(env, cacheKey) {
  const nowMs = Date.now();
  const ttlMs = getTranslationCacheTtlMs(env);
  const cutoffIso = new Date(nowMs - ttlMs).toISOString();
  const mem = getMemoryTranslationCache(env);
  if (mem.has(cacheKey)) {
    const entry = mem.get(cacheKey);
    const val = typeof entry === "string" ? entry : entry?.value;
    const exp = typeof entry === "string" ? Infinity : Number(entry?.expiresAtMs || 0);
    if (val && exp > nowMs) {
      // A02-06: Fixed TTL — cache hits must NOT extend expiration indefinitely.
      setMemoryTranslationCache(mem, cacheKey, val, exp);
      if (env?.DB) {
        try {
          await env.DB.prepare(
            `UPDATE translation_cache SET hit_count = hit_count + 1 WHERE cache_key = ?1 AND updated_at >= ?2`
          ).bind(cacheKey, cutoffIso).run();
        } catch {
          // Ignore if table is not yet migrated
        }
      }
      return val;
    }
    mem.delete(cacheKey);
  }
  if (env?.DB) {
    try {
      const row = await env.DB.prepare(
        `SELECT translation, updated_at FROM translation_cache WHERE cache_key = ?1 AND updated_at >= ?2 LIMIT 1`
      ).bind(cacheKey, cutoffIso).first();
      if (row && typeof row.translation === "string" && row.translation.trim()) {
        const clean = row.translation.trim();
        if (!isSafeForPublicTranslationCache("ok", clean)) {
          return null;
        }
        const rowCreatedMs = Date.parse(row.updated_at);
        const remainingExp = Number.isFinite(rowCreatedMs) ? rowCreatedMs + ttlMs : nowMs + ttlMs;
        setMemoryTranslationCache(mem, cacheKey, clean, remainingExp);
        try {
          await env.DB.prepare(
            `UPDATE translation_cache SET hit_count = hit_count + 1 WHERE cache_key = ?1`
          ).bind(cacheKey).run();
        } catch {
          // Ignore update failure
        }
        return clean;
      }
    } catch {
      // Fail open to live Workers AI if translation_cache table does not exist yet
    }
  }
  return null;
}

async function writeTranslationCache(env, cacheKey, source, target, translation) {
  const nowMs = Date.now();
  const ttlMs = getTranslationCacheTtlMs(env);
  const cutoffIso = new Date(nowMs - ttlMs).toISOString();
  const maxRows = getTranslationCacheMaxRows(env);
  const mem = getMemoryTranslationCache(env);
  setMemoryTranslationCache(mem, cacheKey, translation, nowMs + ttlMs);
  if (env?.DB) {
    try {
      await env.DB.prepare(
        `INSERT INTO translation_cache (cache_key, source_lang, target_lang, translation, hit_count, updated_at)
         VALUES (?1, ?2, ?3, ?4, 1, ?5)
         ON CONFLICT(cache_key) DO UPDATE SET
           translation = excluded.translation,
           hit_count = hit_count + 1,
           updated_at = excluded.updated_at`
      ).bind(cacheKey, source, target, translation, new Date(nowMs).toISOString()).run();
      // Opportunistic TTL expiry & capacity cap cleanup
      await env.DB.prepare(
        `DELETE FROM translation_cache WHERE updated_at < ?1`
      ).bind(cutoffIso).run();
      await env.DB.prepare(
        `DELETE FROM translation_cache
          WHERE cache_key NOT IN (
            SELECT cache_key FROM translation_cache ORDER BY updated_at DESC LIMIT ?1
          )`
      ).bind(maxRows).run();
    } catch {
      // Non-fatal: cache write failure must never fail a successful translation
    }
  }
}

function summarizeArticle(article) {
  const sentenceCount = (article.paragraphs || []).reduce(
    (sum, p) => sum + ((p.sentences && p.sentences.length) || 0),
    0
  );
  return {
    id: article.id,
    version: article.version,
    level: article.level,
    topicRu: article.topicRu,
    topicZh: article.topicZh,
    titleRu: article.titleRu,
    titleZh: article.titleZh,
    summaryRu: article.summaryRu,
    summaryZh: article.summaryZh,
    estimatedMinutes: article.estimatedMinutes,
    paragraphCount: (article.paragraphs || []).length,
    sentenceCount,
    questionCount: (article.questions || []).length
  };
}

function jsonResponse(status, body, extraHeaders = {}) {
  return applySecurityHeaders(
    new Response(JSON.stringify(body), {
      status,
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": "no-store",
        ...extraHeaders
      }
    })
  );
}

function scalarLength(str) {
  return [...str].length;
}

function todayUTC() {
  return new Date().toISOString().slice(0, 10);
}

async function withTimeout(promise, timeoutMs) {
  let timer;
  const timeoutPromise = new Promise((_, reject) => {
    timer = setTimeout(() => {
      const err = new Error("upstream_translation_timeout");
      err.code = "TRANSLATE_TIMEOUT";
      reject(err);
    }, timeoutMs);
  });
  try {
    return await Promise.race([promise, timeoutPromise]);
  } finally {
    clearTimeout(timer);
  }
}

async function checkAndConsumeDailyQuota(env, endpoint, limit) {
  const configuredLimit = Number(limit ?? DAILY_LIMITS[endpoint]);
  const safeLimit = Number.isFinite(configuredLimit)
    ? Math.min(DAILY_LIMITS[endpoint], Math.floor(configuredLimit))
    : 0;
  if (safeLimit <= 0) return false;

  const day = todayUTC();
  if (env?.DB) {
    // Reserve one call atomically across Worker instances, including the first call of the day.
    const updated = await env.DB.prepare(
      `INSERT INTO daily_usage (day_utc, endpoint, count) VALUES (?1, ?2, 1)
       ON CONFLICT(day_utc, endpoint) DO UPDATE SET count = count + 1 WHERE count < ?3`
    ).bind(day, endpoint, safeLimit).run();

    if (updated?.meta?.changes === 1) return true;
    if (updated?.meta?.changes === 0) return false;
    throw new Error("Missing quota result");
  }

  // Only used by the isolated lookup fixtures and injected local translator.
  const store = env?._memoryQuota || (env._memoryQuota = new Map());
  const key = `${day}:${endpoint}`;
  const current = store.get(key) || 0;
  if (current >= safeLimit) return false;
  store.set(key, current + 1);
  return true;
}

async function queryLexemesFromStore(env, foldedQuery) {
  if (env?.DB) {
    const { results } = await env.DB.prepare(`
      SELECT
        l.id AS lexeme_id,
        l.lemma,
        l.stressed_lemma,
        l.pos,
        l.gloss_zh,
        l.examples_json,
        l.revision_url,
        l.license_url,
        l.frequency_rank,
        wf.surface AS matched_surface,
        wf.stressed_surface AS matched_stressed_surface,
        wf.form_label_zh,
        wf.gram_tags_json
      FROM word_forms wf
      JOIN lexemes l ON l.id = wf.lexeme_id
      WHERE wf.folded_surface = ?1
    `).bind(foldedQuery).all();
    return results || [];
  }

  if (typeof env?.lookupRows === "function") {
    return await env.lookupRows(foldedQuery);
  }
  return [];
}

export function normalizeExamplesPayload(rawExamplesJson) {
  if (rawExamplesJson == null || rawExamplesJson === "") {
    return { examples: [], bilingualExamples: [] };
  }
  let parsed = rawExamplesJson;
  if (typeof rawExamplesJson === "string") {
    try {
      parsed = JSON.parse(rawExamplesJson);
    } catch {
      return { examples: [], bilingualExamples: [] };
    }
  }
  if (!Array.isArray(parsed)) {
    return { examples: [], bilingualExamples: [] };
  }
  const examples = [];
  const bilingualExamples = [];
  for (const item of parsed) {
    if (typeof item === "string") {
      const trimmed = item.trim();
      if (!trimmed) continue;
      examples.push(trimmed);
      const parts = trimmed.split(/\s+[—–-]\s+/);
      if (parts.length >= 2) {
        bilingualExamples.push({ ru: parts[0].trim(), zh: parts.slice(1).join(" — ").trim() });
      } else {
        bilingualExamples.push({ ru: trimmed, zh: "" });
      }
    } else if (item && typeof item === "object") {
      const ru = typeof item.ru === "string" ? item.ru.trim() : "";
      const zh = typeof item.zh === "string" ? item.zh.trim() : "";
      if (!ru && !zh) continue;
      if (ru && zh) {
        examples.push(`${ru} — ${zh}`);
      } else {
        examples.push(ru || zh);
      }
      bilingualExamples.push({ ru, zh });
    }
  }
  return { examples, bilingualExamples };
}

function assembleCandidates(rows) {
  const byKey = new Map();
  for (const row of rows) {
    const key = `${row.lexeme_id}::${row.form_label_zh}::${row.matched_stressed_surface || ""}`;
    if (!byKey.has(key)) {
      let gramTags = [];
      try {
        const parsedTags = JSON.parse(row.gram_tags_json || "[]");
        gramTags = Array.isArray(parsedTags) ? parsedTags : [];
      } catch {}
      const { examples, bilingualExamples } = normalizeExamplesPayload(row.examples_json);

      byKey.set(key, {
        id: `${row.lexeme_id}_${row.form_label_zh}`,
        lemma: row.lemma,
        stress: row.matched_stressed_surface || row.stressed_lemma,
        stressedLemma: row.stressed_lemma,
        pos: row.pos,
        gloss: row.gloss_zh,
        forms: row.matched_surface
          ? [{ surface: row.matched_surface, label: row.form_label_zh }]
          : [],
        examples,
        bilingualExamples,
        source: row.revision_url && row.license_url
          ? { revisionURL: row.revision_url, licenseURL: row.license_url }
          : null,
        frequencyRank: row.frequency_rank,
        gramTags
      });
    }
  }
  return [...byKey.values()];
}

async function readJSONBodySafe(request) {
  const contentType = request.headers.get("content-type") || "";
  if (!contentType.toLowerCase().includes("application/json")) {
    return { error: 400 };
  }
  const rawBody = await request.text();
  if (new TextEncoder().encode(rawBody).length > MAX_BODY_BYTES) {
    return { error: 413 };
  }
  try {
    const parsed = JSON.parse(rawBody);
    if (!parsed || typeof parsed !== "object") return { error: 400 };
    return { body: parsed };
  } catch {
    return { error: 400 };
  }
}

export async function handleRequest(request, env = {}) {
  const url = new URL(request.url);

  if (url.pathname === "/v1/health" && request.method === "GET") {
    return jsonResponse(200, {
      ok: true,
      service: "pangyi-api",
      apiVersion: "2.1",
      environment: env.ENVIRONMENT || "dev",
      translateEnabled: String(env.TRANSLATE_ENABLED || "false").toLowerCase() === "true",
      translationCacheEnabled: String(env.TRANSLATE_CACHE_ENABLED || "false").toLowerCase() === "true",
      requireClientSignature: String(env.REQUIRE_CLIENT_SIGNATURE || "false").toLowerCase() === "true",
      syncProtocolVersion: 2,
      billingEnabled: true
    });
  }

  const rateResult = checkIpRateLimit(request, url.pathname, env);
  if (!rateResult.allowed) {
    return jsonResponse(
      429,
      { error: "rate_limited", retryAfterSeconds: rateResult.retryAfterSeconds },
      { "Retry-After": String(rateResult.retryAfterSeconds) }
    );
  }

  const shouldVerifySig =
    String(env.REQUIRE_CLIENT_SIGNATURE || "false").toLowerCase() === "true" ||
    request.headers.has("x-py-signature");
  if (shouldVerifySig) {
    const rawBodyForSig =
      request.method === "GET" || request.method === "HEAD"
        ? ""
        : await request.clone().text();
    const sigCheck = await verifyClientSignature(request, url.pathname, rawBodyForSig, env);
    if (!sigCheck.ok) {
      return jsonResponse(sigCheck.status, { error: sigCheck.error });
    }
  }

  const integrityCheck = checkRuntimeIntegrityHeader(request, env);
  if (!integrityCheck.ok) {
    return jsonResponse(integrityCheck.status, { error: integrityCheck.error });
  }

  if (url.pathname === "/v1/security/challenge" && request.method === "POST") {
    const challengePayload = await issueAttestationChallenge();
    return jsonResponse(200, challengePayload);
  }

  const authArenaResponse = await handleAuthAndArenaRequest(
    request,
    env,
    url,
    readJSONBodySafe,
    jsonResponse
  );
  if (authArenaResponse) {
    return authArenaResponse;
  }

  const billingResponse = await handleBillingRequest(
    request,
    env,
    url,
    readJSONBodySafe,
    jsonResponse
  );
  if (billingResponse) {
    return billingResponse;
  }

  if (request.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  const contentType = request.headers.get("content-type") || "";
  if (!contentType.toLowerCase().includes("application/json")) {
    return jsonResponse(400, { error: "invalid_content_type" });
  }

  const rawBody = await request.text();
  const maxBytes = url.pathname === "/v1/sync/push" ? 512 * 1024 : MAX_BODY_BYTES;
  if (new TextEncoder().encode(rawBody).length > maxBytes) {
    return jsonResponse(413, { error: "payload_too_large" });
  }

  let payload;
  try {
    payload = JSON.parse(rawBody);
  } catch {
    return jsonResponse(400, { error: "invalid_json" });
  }

  if (!payload || typeof payload !== "object") {
    return jsonResponse(400, { error: "invalid_payload" });
  }

  if (isCloudAccountRoute(url.pathname)) {
    const cloudRes = await handleCloudAccountRoute(url.pathname, request, payload, env);
    return applySecurityHeaders(cloudRes);
  }

  if (url.pathname === "/v1/grammar") {
    return jsonResponse(200, grammar);
  }

  if (url.pathname === "/v1/wordbooks") {
    return jsonResponse(200, wordbooks);
  }

  if (url.pathname === "/v1/alphabet") {
    return jsonResponse(200, alphabet);
  }

  if (url.pathname === "/v1/morphology") {
    return jsonResponse(200, morphology);
  }

  if (url.pathname === "/v1/listening") {
    return jsonResponse(200, listening);
  }

  if (url.pathname === "/v1/speaking") {
    return jsonResponse(200, speaking);
  }

  if (url.pathname === "/v1/exams") {
    return jsonResponse(200, exams);
  }

  if (url.pathname === "/v1/lexicon") {
    return jsonResponse(200, lexicon);
  }

  if (url.pathname === "/v1/assist") {
    return jsonResponse(200, assist);
  }

  if (url.pathname === "/v1/resources") {
    return jsonResponse(200, resources);
  }

  if (url.pathname === "/v1/reading/list") {
    return jsonResponse(200, {
      version: reading.version,
      language: reading.language,
      sampleSummary: summarizeArticle(reading.sampleArticle),
      articles: (reading.articles || []).map(summarizeArticle)
    });
  }

  if (url.pathname === "/v1/reading/article") {
    const id = typeof payload.id === "string" ? payload.id.trim() : "";
    if (!id || id.length > 64) {
      return jsonResponse(422, { error: "invalid_article_id" });
    }
    const match = reading.sampleArticle?.id === id
      ? reading.sampleArticle
      : (reading.articles || []).find((item) => item.id === id);
    if (!match) {
      return jsonResponse(404, { error: "article_not_found" });
    }
    return jsonResponse(200, {
      version: reading.version,
      language: reading.language,
      article: match
    });
  }

  if (url.pathname === "/v1/reading/news") {
    return jsonResponse(200, {
      version: reading.version,
      language: reading.language,
      items: reading.newsItems || []
    });
  }

  if (url.pathname === "/v1/lookup") {
    if (typeof payload.query !== "string") {
      return jsonResponse(422, { error: "invalid_query" });
    }
    const cleanQuery = normalizeRussian(payload.query);
    if (!cleanQuery || scalarLength(cleanQuery) > MAX_QUERY_SCALARS) {
      return jsonResponse(422, { error: "invalid_query_length" });
    }
    if (payload.context !== undefined && payload.context !== null) {
      if (typeof payload.context !== "string" || scalarLength(payload.context) > MAX_CONTEXT_SCALARS) {
        return jsonResponse(422, { error: "invalid_context" });
      }
    }

    let allowed;
    try {
      allowed = await checkAndConsumeDailyQuota(env, "lookup", env.DAILY_LOOKUP_LIMIT);
    } catch {
      return jsonResponse(503, { error: "quota_store_unavailable" });
    }
    if (!allowed) {
      return jsonResponse(429, { error: "quota_exceeded" });
    }

    const folded = foldYo(cleanQuery);
    const rows = await queryLexemesFromStore(env, folded);
    const rawCandidates = assembleCandidates(rows);
    const ranked = rankCandidatesWithContext(rawCandidates, cleanQuery, payload.context || "");

    const entries = ranked.map(({ id, lemma, stress, gloss, forms, examples, bilingualExamples, source }) => ({
      id,
      lemma,
      stress,
      gloss,
      forms,
      examples,
      bilingualExamples,
      source
    }));

    return jsonResponse(200, { entries });
  }

  if (url.pathname === "/v1/translate") {
    const { text, source, target } = payload;
    if (typeof text !== "string" || !text.trim() || scalarLength(text.trim()) > MAX_TRANSLATE_SCALARS) {
      return jsonResponse(422, { error: "invalid_text" });
    }
    const validLangs = new Set(["zh-Hans", "ru"]);
    if (!validLangs.has(source) || !validLangs.has(target) || source === target) {
      return jsonResponse(422, { error: "invalid_direction" });
    }

    if (String(env.TRANSLATE_ENABLED || "false").toLowerCase() !== "true") {
      return jsonResponse(429, { error: "translate_disabled" });
    }

    const provider = typeof env.translateProvider === "function" ? env.translateProvider : null;
    if (!provider && typeof env.AI?.run !== "function") {
      return jsonResponse(503, { error: "provider_unconfigured" });
    }
    if (!provider && !env.DB) {
      return jsonResponse(503, { error: "quota_store_unconfigured" });
    }

    const userQuota = await checkAndConsumeUserTranslateQuota(request, env);
    if (userQuota && !userQuota.allowed) {
      return jsonResponse(429, {
        error: "user_quota_exceeded",
        tier: userQuota.tier,
        used: userQuota.used,
        limit: userQuota.limit,
        remaining: 0,
        upgradeRequired: userQuota.upgradeRequired
      });
    }

    const cleanText = text.trim();
    const cacheEnabled = String(env.TRANSLATE_CACHE_ENABLED || "false").toLowerCase() === "true";
    if (!cacheEnabled) {
      // A02-03: Immediately clear any surviving in-memory cache entries when cache is disabled.
      purgeMemoryTranslationCache(env);
    }
    const rawPhraseId = typeof payload.publicPhraseId === "string" ? payload.publicPhraseId.trim() : "";
    const publicOnlyMode = String(env.TRANSLATE_CACHE_PUBLIC_ONLY || "false").toLowerCase() === "true";
    const phraseApproved = rawPhraseId
      ? APPROVED_PUBLIC_PHRASE_IDS.has(rawPhraseId)
      : !publicOnlyMode;
    const contentVersion = String(env.TRANSLATE_CACHE_VERSION || "2026.1").trim() || "2026.1";
    const sourceCacheable = cacheEnabled && phraseApproved && isSafeForPublicTranslationCache(cleanText);
    const cacheKey = sourceCacheable
      ? await buildVersionedTranslationCacheKey({
          source,
          target,
          text: cleanText,
          publicPhraseId: rawPhraseId,
          contentVersion,
        })
      : null;

    if (cacheEnabled && cacheKey) {
      const cachedTranslation = await readTranslationCache(env, cacheKey);
      if (cachedTranslation) {
        const responseBody = { translation: cachedTranslation, cached: true };
        const extraHeaders = { "X-Pangyi-Translate-Cache": "HIT" };
        if (userQuota) {
          responseBody.quota = {
            tier: userQuota.tier,
            used: userQuota.used,
            limit: userQuota.limit,
            remaining: userQuota.remaining
          };
          extraHeaders["X-Pangyi-Tier"] = userQuota.tier;
          extraHeaders["X-Pangyi-Quota-Remaining"] = String(userQuota.remaining);
        }
        return jsonResponse(200, responseBody, extraHeaders);
      }
    }

    let allowed;
    try {
      allowed = await checkAndConsumeDailyQuota(env, "translate", env.DAILY_TRANSLATE_LIMIT);
    } catch {
      return jsonResponse(503, { error: "quota_store_unavailable" });
    }
    if (!allowed) {
      return jsonResponse(429, { error: "quota_exceeded" });
    }

    const langMap = { "zh-Hans": "zh", ru: "ru" };
    const configuredTimeout = Number(env.TRANSLATE_TIMEOUT_MS);
    const timeoutMs = Number.isFinite(configuredTimeout) && configuredTimeout >= 50
      ? Math.min(25_000, configuredTimeout)
      : DEFAULT_TRANSLATE_TIMEOUT_MS;

    let translated;
    try {
      const translatePromise = provider
        ? Promise.resolve(env.translateProvider(cleanText, source, target))
        : env.AI.run("@cf/meta/m2m100-1.2b", {
            text: cleanText,
            source_lang: langMap[source],
            target_lang: langMap[target]
          }).then((res) => res?.translated_text);
      translated = await withTimeout(translatePromise, timeoutMs);
    } catch (err) {
      if (err?.code === "TRANSLATE_TIMEOUT") {
        return jsonResponse(504, { error: "upstream_translation_timeout", retryable: true });
      }
      return jsonResponse(502, { error: "upstream_translation_failed" });
    }
    if (typeof translated !== "string" || !translated.trim()) {
      return jsonResponse(502, { error: "empty_upstream_translation" });
    }
    const cleanTranslated = translated.trim();
    const outputCacheable = sourceCacheable && isSafeForPublicTranslationCache(cleanText, cleanTranslated);
    if (outputCacheable && cacheKey) {
      await writeTranslationCache(env, cacheKey, source, target, cleanTranslated);
    }
    const responseBody = { translation: cleanTranslated };
    const extraHeaders = {};
    if (cacheEnabled) {
      responseBody.cached = false;
      extraHeaders["X-Pangyi-Translate-Cache"] = outputCacheable ? "MISS" : "BYPASS-PRIVATE";
    }
    if (userQuota) {
      responseBody.quota = {
        tier: userQuota.tier,
        used: userQuota.used,
        limit: userQuota.limit,
        remaining: userQuota.remaining
      };
      extraHeaders["X-Pangyi-Tier"] = userQuota.tier;
      extraHeaders["X-Pangyi-Quota-Remaining"] = String(userQuota.remaining);
    }
    return jsonResponse(200, responseBody, extraHeaders);
  }

  return jsonResponse(404, { error: "not_found" });
}

export default {
  async fetch(request, env) {
    return handleRequest(request, env);
  }
};
