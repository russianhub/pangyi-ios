import { createServer } from "node:https";
import { readFileSync } from "node:fs";

const agent = "Pangyi-iOS/0.1 development (https://github.com/russianhub/pangyi-ios)";
const corpus = readFileSync(new URL("../docs/translation-corpus.tsv", import.meta.url), "utf8")
  .trimEnd().split("\n").slice(1).map(line => line.split("\t"));
const samples = new Set(corpus.map(([, , source, target, text]) => JSON.stringify([source, target, text])));
const words = new Map([
  ["книга", ["книга"]], ["книгами", ["книга"]], ["书", ["книга"]],
  ["читать", ["читать"]], ["читают", ["читать"]],
  ["идти", ["идти"]], ["шла", ["идти"]],
  ["окно", ["окно"]], ["окна", ["окно"]],
  ["стать", ["стать"]], ["сталь", ["сталь"]], ["стали", ["стать", "сталь"]],
  ["ёлка", ["ёлка"]], ["ёлками", ["ёлка"]],
]);
const limits = new Map([["translate", 8], ["lookup", 8]]);
const cache = new Map();

class ServiceFault extends Error {
  constructor(status) {
    super(`Service status ${status}`);
    this.status = status;
  }
}

async function bodyOf(request) {
  let total = 0;
  const chunks = [];
  for await (const chunk of request) {
    total += chunk.length;
    if (total > 4_096) throw new ServiceFault(413);
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString("utf8"));
  } catch {
    throw new ServiceFault(400);
  }
}

async function getJSON(url) {
  const response = await fetch(url, {
    headers: { "User-Agent": agent, Accept: "application/json" },
    redirect: "error", signal: AbortSignal.timeout(7_500),
  });
  if (response.status === 429) throw new ServiceFault(429);
  if (!response.ok) throw new ServiceFault(503);
  return response.json();
}

async function translate({ source, target, text }) {
  const url = new URL("https://api.mymemory.translated.net/get");
  const language = value => value === "ru" ? "ru" : "zh-CN";
  url.searchParams.set("langpair", `${language(source)}|${language(target)}`);
  url.searchParams.set("q", text);
  const result = await getJSON(url);
  if (result.quotaFinished || Number(result.responseStatus) === 429) throw new ServiceFault(429);
  const translation = result.responseData?.translatedText?.trim();
  if (Number(result.responseStatus) !== 200 || !translation) throw new ServiceFault(503);
  return { translation };
}

async function fetchLexeme(query) {
  const data = await getJSON(`https://ru.wiktionary.org/w/rest.php/v1/page/${encodeURIComponent(query)}`);
  if (!data.license?.url?.startsWith("https://creativecommons.org/licenses/by-sa/4.0/") ||
      !Number.isInteger(data.latest?.id) || typeof data.source !== "string") {
    throw new ServiceFault(503);
  }
  const russian = data.source.split(/^=\s*\{\{-ru-\}\}\s*=\s*$/m)[1]?.split(/^=\s*\{\{-.*?\}\}\s*=\s*$/m)[0];
  const meaning = russian?.match(/^====\s*Значение\s*====\s*\n# (.+)$/m)?.[1];
  if (!meaning) throw new ServiceFault(503);
  const gloss = meaning.replace(/^(?:\{\{[^{}]+\}\}[, ]*)+/, "").split("{{", 1)[0].replace(/\[\[(?:[^\]|]+\|)?([^\]]+)\]\]/g, "$1").trim();
  if (!gloss || /[{}<>\[\]]/.test(gloss)) throw new ServiceFault(503);
  const candidate = russian.match(/\{\{transcriptions?-ru\|([^|{}\n]+)/)?.[1]?.trim();
  const stress = candidate && candidate.includes("\u0301") &&
    candidate.replaceAll("\u0301", "").normalize("NFC") === query ? candidate : undefined;
  return {
    id: `ruwiktionary:${data.id}`, lemma: query, gloss, stress,
    source: {
      revisionURL: `https://ru.wiktionary.org/w/index.php?oldid=${data.latest.id}`,
      licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/",
    },
  };
}

function respond(response, status, result) {
  response.writeHead(status, { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" });
  response.end(JSON.stringify(result));
}

const options = {
  key: readFileSync(process.env.PANGYI_DEV_TLS_KEY),
  cert: readFileSync(process.env.PANGYI_DEV_TLS_CERT),
};
createServer(options, async (request, response) => {
  try {
    const route = request.url === "/v1/translate" ? "translate" :
      request.url === "/v1/lookup" ? "lookup" : null;
    if (!route || request.method !== "POST") throw new ServiceFault(404);
    if (!request.headers["content-type"]?.startsWith("application/json")) throw new ServiceFault(415);
    const input = await bodyOf(request);
    if (!input || typeof input !== "object") throw new ServiceFault(400);
    const key = route === "translate" ? JSON.stringify([input.source, input.target, input.text]) : input.query;
    if (route === "translate" ? !samples.has(key) : !words.has(key)) throw new ServiceFault(422);

    const cacheKey = `${route}:${key}`;
    if (!cache.has(cacheKey)) {
      const cost = route === "translate" ? 1 : words.get(key).length;
      const remaining = limits.get(route);
      if (remaining < cost) throw new ServiceFault(429);
      limits.set(route, remaining - cost);
      const result = route === "translate" ? translate(input) :
        Promise.all(words.get(key).map(fetchLexeme)).then(entries => ({ entries }));
      cache.set(cacheKey, result);
      result.catch(() => cache.delete(cacheKey));
    }
    respond(response, 200, await cache.get(cacheKey));
  } catch (error) {
    const status = error instanceof ServiceFault ? error.status : 503;
    respond(response, status, { error: "development_service_error" });
  }
}).listen(Number(process.env.PANGYI_DEV_PORT ?? 9443), "127.0.0.1", () => {
  process.stdout.write("Pangyi development API listening on loopback.\n");
});
