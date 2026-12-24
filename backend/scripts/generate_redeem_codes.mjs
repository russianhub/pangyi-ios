#!/usr/bin/env node
/**
 * Offline Redeem Code Batch Generator for Pangyi Pro (Android CN / Cross-Platform)
 *
 * Generates cryptographically strong `PY-XXXX-XXXX-XXXX` redemption codes locally and outputs:
 * 1. SQL file with SHA-256 hashes ready to apply to Cloudflare D1 (`wrangler d1 execute ... --file=...`)
 * 2. CSV file with plaintext codes for private-channel / e-commerce fulfillment (KEEP SECRET, DO NOT COMMIT!)
 *
 * Usage:
 *   node backend/scripts/generate_redeem_codes.mjs --plan pro_365d --count 20 --batch launch_2026
 */
import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import {
  REDEEM_PLAN_SPECS,
  generateFormattedRedeemCode,
  normalizeRedeemCode,
  sha256Hex
} from "../src/billing.mjs";

function parseArgs(argv) {
  const opts = { plan: "pro_365d", count: 10, maxUses: 1, batch: `batch_${new Date().toISOString().slice(0, 10)}`, expiresAt: null, sqlOut: null, csvOut: null };
  for (let i = 2; i < argv.length; i++) {
    const arg = argv[i];
    const next = argv[i + 1];
    if (arg === "--plan" && next) { opts.plan = next; i++; }
    else if (arg === "--count" && next) { opts.count = Math.max(1, Math.min(500, Number(next) || 10)); i++; }
    else if (arg === "--max-uses" && next) { opts.maxUses = Math.max(1, Math.min(10000, Number(next) || 1)); i++; }
    else if (arg === "--batch" && next) { opts.batch = next; i++; }
    else if (arg === "--expires-at" && next) { opts.expiresAt = next; i++; }
    else if (arg === "--sql-out" && next) { opts.sqlOut = next; i++; }
    else if (arg === "--csv-out" && next) { opts.csvOut = next; i++; }
  }
  return opts;
}

function sqlQuote(str) {
  return `'${String(str).replace(/'/g, "''")}'`;
}

async function main() {
  const opts = parseArgs(process.argv);
  const spec = REDEEM_PLAN_SPECS[opts.plan];
  if (!spec) {
    console.error(`Unknown plan "${opts.plan}". Valid plans: ${Object.keys(REDEEM_PLAN_SPECS).join(", ")}`);
    process.exit(1);
  }

  const nowIso = new Date().toISOString();
  const sqlLines = [
    `-- Pangyi Pro Redeem Codes Batch: ${opts.batch} (${spec.planId}, count=${opts.count})`,
    `-- Generated at ${nowIso} (plaintext codes are NOT stored in this SQL)`
  ];
  const csvLines = ["code,plan_id,title_zh,duration_days,is_lifetime,max_uses,batch_name,expires_at"];

  for (let i = 0; i < opts.count; i++) {
    const formatted = generateFormattedRedeemCode();
    const canonical = normalizeRedeemCode(formatted);
    const hash = await sha256Hex(canonical);
    const prefix = formatted.slice(0, 7);
    const expiresSql = opts.expiresAt ? sqlQuote(opts.expiresAt) : "NULL";

    sqlLines.push(
      `INSERT INTO redeem_codes (code_hash, code_prefix, plan_id, duration_days, is_lifetime, batch_name, max_uses, used_count, expires_at, revoked, created_at) ` +
      `VALUES (${sqlQuote(hash)}, ${sqlQuote(prefix)}, ${sqlQuote(spec.planId)}, ${spec.durationDays}, ${spec.isLifetime ? 1 : 0}, ${sqlQuote(opts.batch)}, ${opts.maxUses}, 0, ${expiresSql}, 0, ${sqlQuote(nowIso)});`
    );
    csvLines.push(
      `${formatted},${spec.planId},${spec.titleZh},${spec.durationDays},${spec.isLifetime ? 1 : 0},${opts.maxUses},${opts.batch},${opts.expiresAt || ""}`
    );
  }

  if (opts.sqlOut) {
    writeFileSync(resolve(opts.sqlOut), sqlLines.join("\n") + "\n", "utf8");
    console.log(`Wrote D1 SQL to ${opts.sqlOut}`);
  }
  if (opts.csvOut) {
    writeFileSync(resolve(opts.csvOut), csvLines.join("\n") + "\n", "utf8");
    console.log(`Wrote plaintext CSV to ${opts.csvOut} (KEEP SECRET, DO NOT COMMIT)`);
  }
  if (!opts.sqlOut && !opts.csvOut) {
    console.log("=== CSV (Plaintext Codes) ===");
    console.log(csvLines.join("\n"));
    console.log("\n=== D1 SQL (Hashed Only) ===");
    console.log(sqlLines.join("\n"));
  }
}

main();
