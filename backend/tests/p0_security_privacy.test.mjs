import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { handleRequest, isSafeForPublicTranslationCache } from "../src/worker.mjs";

test("P0-5.2: isSafeForPublicTranslationCache allows short generic phrases and rejects PII/private text", () => {
  // Allowed generic short phrases
  assert.equal(isSafeForPublicTranslationCache("你好，请问地铁站在哪里？"), true);
  assert.equal(isSafeForPublicTranslationCache("Здравствуйте!"), true);
  assert.equal(isSafeForPublicTranslationCache("Спасибо за помощь", "谢谢你的帮助"), true);

  // Rejected private / sensitive inputs
  assert.equal(isSafeForPublicTranslationCache("联系邮箱 alice@example.com"), false);
  assert.equal(isSafeForPublicTranslationCache("https://example.com/private"), false);
  assert.equal(isSafeForPublicTranslationCache("电话 13800138000"), false);
  assert.equal(isSafeForPublicTranslationCache("护照号码 E12345678"), false);
  assert.equal(isSafeForPublicTranslationCache("这份合同的违约条款需要修改"), false);
  assert.equal(isSafeForPublicTranslationCache("Номер договора и паспортные данные"), false);
  assert.equal(isSafeForPublicTranslationCache("My password is secret"), false);
  assert.equal(isSafeForPublicTranslationCache("第一行\n第二行"), false);
  assert.equal(isSafeForPublicTranslationCache("这是一段超过四十个字符的长文本用于模拟用户私人聊天或者商务邮件正文不应该进入公共缓存"), false);

  // Rejected when translated output contains sensitive content
  assert.equal(isSafeForPublicTranslationCache("请发给我", "Email: bob@example.com"), false);
  assert.equal(isSafeForPublicTranslationCache("请核对", "1234567890"), false);
});

test("P0-5.2: /v1/translate bypasses cache for private content even when cache flag is enabled", async () => {
  let dbWrites = 0;
  let aiCalls = 0;
  const env = {
    ENVIRONMENT: "dev",
    TRANSLATE_ENABLED: "true",
    TRANSLATE_CACHE_ENABLED: "true",
    REQUIRE_CLIENT_SIGNATURE: "false",
    DAILY_TRANSLATE_LIMIT: "100",
    translateProvider: async (text) => {
      aiCalls += 1;
      return `TR:${text}`;
    },
    DB: {
      prepare(sql) {
        return {
          bind() { return this; },
          async first() { return { count: 0 }; },
          async run() {
            if (/INSERT INTO translation_cache/i.test(sql)) dbWrites += 1;
            return { meta: { changes: 1 } };
          }
        };
      }
    }
  };

  const res = await handleRequest(
    new Request("https://api.test/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        text: "我的邮箱是 user@example.com",
        source: "zh-Hans",
        target: "ru"
      })
    }),
    env
  );
  assert.equal(res.status, 200);
  assert.equal(res.headers.get("X-Pangyi-Translate-Cache"), "BYPASS-PRIVATE");
  assert.equal(aiCalls, 1);
  assert.equal(dbWrites, 0);
  assert.equal(env._memoryTranslationCache?.size ?? 0, 0);
});

test("P0-5.2: wrangler.toml disables TRANSLATE_CACHE_ENABLED by default in dev and production", () => {
  const toml = readFileSync(new URL("../wrangler.toml", import.meta.url), "utf8");
  const trueMatches = toml.match(/TRANSLATE_CACHE_ENABLED\s*=\s*"true"/g) || [];
  const falseMatches = toml.match(/TRANSLATE_CACHE_ENABLED\s*=\s*"false"/g) || [];
  assert.equal(trueMatches.length, 0);
  assert.equal(falseMatches.length, 2);
});

test("P0-5.1: deploy-worker.yml removes plaintext SQL uploads and enforces mandatory encrypted backup artifacts", () => {
  const yml = readFileSync(new URL("../../.github/workflows/deploy-worker.yml", import.meta.url), "utf8");
  assert.equal(/path:\s*backend\/backups\/\*\.sql\b(?!\.enc)/.test(yml), false);
  assert.match(yml, /DEV_BACKUP_SKIPPED_EMPTY != 'true'/);
  assert.match(yml, /if-no-files-found:\s*error/);
  assert.match(yml, /PROD_ENCRYPTED_BACKUP_READY == 'true'/);
  assert.match(yml, /backend\/backups\/\*\.sql\.enc/);
});

test("P0-5.1: backup_d1.sh sets umask 077 and supports AES-256-CBC PBKDF2 encryption with plaintext cleanup", () => {
  const sh = readFileSync(new URL("../scripts/backup_d1.sh", import.meta.url), "utf8");
  assert.match(sh, /umask 077/);
  assert.match(sh, /openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt/);
  assert.match(sh, /rm -f -- "\$SQL_FILE"/);
  assert.match(sh, /sha256sum/);
});
