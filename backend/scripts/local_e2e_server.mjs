import https from "node:https";
import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import { execFileSync } from "node:child_process";
import { X509Certificate } from "node:crypto";
import { once } from "node:events";
import { fileURLToPath, pathToFileURL } from "node:url";
import { DatabaseSync } from "node:sqlite";
import { handleRequest } from "../src/worker.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const backendDir = path.resolve(__dirname, "..");

function createD1DatabaseFromSQL() {
  const db = new DatabaseSync(":memory:");
  const schemaSQL = fs.readFileSync(path.join(backendDir, "schema.sql"), "utf8");
  const seedSQL = fs.readFileSync(path.join(backendDir, "seed_verified.sql"), "utf8");
  db.exec(schemaSQL);
  db.exec(seedSQL);

  return {
    close: () => db.close(),
    prepare(sql) {
      const stmt = db.prepare(sql);
      return {
        bind(...params) {
          const bound = Object.fromEntries(params.map((value, index) => ["?" + (index + 1), value]));
          return {
            run: () => ({ meta: { changes: stmt.run(bound).changes } }),
            all: () => ({ results: stmt.all(bound) }),
          };
        }
      };
    }
  };
}

function generateEphemeralCert() {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "pangyi-e2e-tls-"));
  const keyPath = path.join(tmpDir, "server.key");
  const certPath = path.join(tmpDir, "server.pem");
  const configPath = path.join(tmpDir, "openssl.cnf");
  try {
    fs.writeFileSync(configPath, [
      "[req]", "distinguished_name=dn", "x509_extensions=tls", "prompt=no",
      "[dn]", "CN=127.0.0.1",
      "[tls]", "subjectAltName=IP:127.0.0.1", "extendedKeyUsage=serverAuth",
    ].join("\n") + "\n");
    execFileSync("openssl", [
      "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
      "-config", configPath, "-keyout", keyPath, "-out", certPath,
    ], { stdio: "pipe", timeout: 10_000 });
    return { key: fs.readFileSync(keyPath), cert: fs.readFileSync(certPath) };
  } finally {
    for (const file of [keyPath, certPath, configPath]) fs.rmSync(file, { force: true });
    fs.rmdirSync(tmpDir);
  }
}

export async function startLocalE2EServer(options = {}) {
  const { delayMs = 0, failMode = null } = options;
  const tls = generateEphemeralCert();
  const db = createD1DatabaseFromSQL();
  let apiRequestCount = 0;

  const env = {
    DB: db,
    DAILY_LOOKUP_LIMIT: "1000",
    TRANSLATE_ENABLED: "true",
    DAILY_TRANSLATE_LIMIT: "2",
    AI: {
      async run(model, { text, source_lang, target_lang }) {
        if (model !== "@cf/meta/m2m100-1.2b") throw new Error("Unexpected model");
        if (source_lang === "zh" && target_lang === "ru" && text === "你好") {
          return { translated_text: "Привет" };
        }
        if (source_lang === "ru" && target_lang === "zh" && text === "Спасибо") {
          return { translated_text: "谢谢" };
        }
        throw new Error("Unexpected translation fixture");
      }
    }
  };

  const server = https.createServer({ key: tls.key, cert: tls.cert }, async (req, res) => {
    try {
      const url = new URL(req.url || "/", "https://127.0.0.1");
      if (req.method === "GET" && url.pathname === "/__stats") {
        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ apiRequestCount }));
        return;
      }

      apiRequestCount += 1;
      const chunks = [];
      for await (const chunk of req) chunks.push(chunk);
      const bodyBuffer = Buffer.concat(chunks);

      const headers = new Headers();
      for (const [k, v] of Object.entries(req.headers)) {
        if (typeof v === "string") headers.set(k, v);
      }

      const webRequest = new Request(url.toString(), {
        method: req.method,
        headers,
        body: req.method === "GET" || req.method === "HEAD" ? undefined : bodyBuffer
      });

      if (delayMs > 0) {
        await new Promise((resolve) => setTimeout(resolve, delayMs));
      }
      let webResponse;
      if (failMode === "d1" && url.pathname === "/v1/translate") {
        webResponse = new Response(JSON.stringify({ error: "quota_store_unavailable" }), { status: 503, headers: { "Content-Type": "application/json" } });
      } else if (failMode === "model" && url.pathname === "/v1/translate") {
        webResponse = new Response(JSON.stringify({ error: "upstream_translation_failed" }), { status: 502, headers: { "Content-Type": "application/json" } });
      } else if (failMode === "429" && url.pathname === "/v1/translate") {
        webResponse = new Response(JSON.stringify({ error: "quota_exceeded" }), { status: 429, headers: { "Content-Type": "application/json" } });
      } else {
        webResponse = await handleRequest(webRequest, env);
      }
      const respBytes = Buffer.from(await webResponse.arrayBuffer());
      const respHeaders = {};
      webResponse.headers.forEach((value, key) => {
        respHeaders[key] = value;
      });
      res.writeHead(webResponse.status, respHeaders);
      res.end(respBytes);
    } catch (err) {
      res.writeHead(500, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ error: String(err?.message || err) }));
    }
  });

  try {
    server.listen(0, "127.0.0.1");
    await once(server, "listening");
  } catch (error) {
    db.close();
    throw error;
  }
  const address = server.address();
  const baseURL = `https://127.0.0.1:${address.port}`;

  return {
    baseURL,
    certificate: tls.cert,
    getApiRequestCount: () => apiRequestCount,
    close: async () => {
      await new Promise((resolve) => {
        server.close(resolve);
        server.closeAllConnections();
      });
      db.close();
    }
  };
}

async function selfTest() {
  const srv = await startLocalE2EServer();
  try {
    const post = (body) => new Promise((resolve, reject) => {
      const data = JSON.stringify(body);
      const request = https.request(srv.baseURL + "/v1/lookup", {
        method: "POST",
        ca: srv.certificate,
        timeout: 5_000,
        headers: { "Content-Type": "application/json", "Content-Length": Buffer.byteLength(data) },
      }, async (response) => {
        try {
          let result = "";
          response.setEncoding("utf8");
          for await (const chunk of response) result += chunk;
          if (response.statusCode !== 200) throw new Error("Lookup HTTP " + response.statusCode);
          resolve(JSON.parse(result));
        } catch (error) {
          reject(error);
        }
      });
      request.on("error", reject);
      request.on("timeout", () => request.destroy(new Error("Local lookup timed out")));
      request.end(data);
    });
    const verbRes = await post({ query: "стали", context: "Мы стали друзьями." });
    const nounRes = await post({ query: "стали", context: "Нож сделан из стали." });
    if (verbRes.entries?.[0]?.lemma !== "стать" || nounRes.entries?.[0]?.lemma !== "сталь") {
      throw new Error(`Disambiguation mismatch: ${JSON.stringify({ verbRes, nounRes })}`);
    }
    console.log(`LOCAL_E2E_SELF_TEST=PASS REQUESTS=${srv.getApiRequestCount()} VERB_TOP1=${verbRes.entries[0].lemma} NOUN_TOP1=${nounRes.entries[0].lemma}`);
  } finally {
    await srv.close();
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (process.argv.includes("--self-test")) {
    await selfTest();
  } else {
    const srv = await startLocalE2EServer();
    const certificate = new X509Certificate(srv.certificate).raw.toString("base64");
    process.stdout.write(`READY ${srv.baseURL}\nCERT ${certificate}\n`);
    const shutdown = () => srv.close();
    process.once("SIGTERM", shutdown);
    process.once("SIGINT", shutdown);
  }
}
