#!/usr/bin/env node
/**
 * Pangyi Commercialization Operator CLI (`billing_ops.mjs`)
 *
 * Zero-dependency CLI that signs requests with PY-HMAC-V1 + x-billing-admin-secret
 * to inspect live commercial KPIs, issue remote redeem code batches, or revoke leaked codes.
 *
 * Usage:
 *   BILLING_ADMIN_SECRET=... node backend/scripts/billing_ops.mjs stats --env production
 *   BILLING_ADMIN_SECRET=... node backend/scripts/billing_ops.mjs generate --env dev --plan pro_365d --count 10 --batch seed_b1 --csv-out /tmp/seed_b1.csv
 *   BILLING_ADMIN_SECRET=... node backend/scripts/billing_ops.mjs revoke --env dev --code PY-XXXX-XXXX-XXXX
 *   BILLING_ADMIN_SECRET=... node backend/scripts/billing_ops.mjs revoke --env dev --batch seed_b1
 */

import crypto from "node:crypto";
import fs from "node:fs";
import { computeExpectedSignature } from "../src/security_guard.mjs";

const ENV_URLS = {
  production: "https://pangyi-ios-api.knm376870.workers.dev",
  dev: "https://pangyi-ios-api-dev.knm376870.workers.dev"
};

function parseArgs(argv) {
  const args = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    const token = argv[i];
    if (token.startsWith("--")) {
      const key = token.slice(2);
      const next = argv[i + 1];
      if (!next || next.startsWith("--")) {
        args[key] = true;
      } else {
        args[key] = next;
        i++;
      }
    } else {
      args._.push(token);
    }
  }
  return args;
}

async function signedAdminRequest({ baseUrl, method, pathname, queryString = "", bodyObj, adminSecret }) {
  const rawBody = bodyObj ? JSON.stringify(bodyObj) : "";
  const timestamp = String(Math.floor(Date.now() / 1000));
  const nonce = crypto.randomBytes(16).toString("hex");
  const signature = await computeExpectedSignature({
    method,
    pathname,
    timestamp,
    nonce,
    rawBody
  });

  const headers = {
    "x-py-timestamp": timestamp,
    "x-py-nonce": nonce,
    "x-py-signature": signature,
    "x-billing-admin-secret": adminSecret
  };
  if (rawBody) {
    headers["content-type"] = "application/json";
  }

  const res = await fetch(`${baseUrl}${pathname}${queryString}`, {
    method,
    headers,
    body: rawBody || undefined
  });
  const text = await res.text();
  let json;
  try {
    json = JSON.parse(text);
  } catch {
    json = { raw: text };
  }
  return { status: res.status, json };
}

function printHelp() {
  console.log(`Pangyi Billing Operator CLI

Subcommands:
  stats      Show live user, Pro conversion, redeem batch & translate usage KPIs
  codes      List issued code metadata by --batch / --status (active|exhausted|revoked|all)
  generate   Issue a batch of redeem codes directly into D1 via admin API
  revoke     Revoke a single redeem code (--code) or an entire batch (--batch)
  grant      Directly grant/extend Pro to a user (--username or --user-id, --plan or --days)

Common Options:
  --env <dev|production>   Target Worker environment (default: dev)
  --base-url <url>         Override Worker base URL
  --secret <secret>        Admin secret (or set BILLING_ADMIN_SECRET env var)
`);
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const cmd = args._[0];
  if (!cmd || args.help || args.h) {
    printHelp();
    process.exit(0);
  }

  const envName = String(args.env || "dev").toLowerCase();
  const baseUrl = String(args["base-url"] || ENV_URLS[envName] || "").replace(/\/+$/, "");
  if (!baseUrl) {
    console.error(`Unknown --env "${envName}". Use dev or production, or pass --base-url.`);
    process.exit(1);
  }

  const adminSecret = String(args.secret || process.env.BILLING_ADMIN_SECRET || "").trim();
  if (!adminSecret) {
    console.error("Missing admin secret. Set BILLING_ADMIN_SECRET or pass --secret.");
    process.exit(1);
  }

  if (cmd === "stats") {
    const { status, json } = await signedAdminRequest({
      baseUrl,
      method: "GET",
      pathname: "/v1/billing/admin/stats",
      adminSecret
    });
    if (status !== 200) {
      console.error(`HTTP ${status}:`, JSON.stringify(json, null, 2));
      process.exit(1);
    }
    console.log(`\n=== Pangyi Commercial KPIs (${envName} · ${json.dayUtc}) ===`);
    console.log(`Users      : total=${json.users.total}, activePro=${json.users.activePro} (lifetime=${json.users.lifetimePro}), conversion=${json.users.conversionRatePct}%`);
    console.log(`Pro Source : AppStore=${json.users.proBySource.appStore}, RedeemCode=${json.users.proBySource.redeemCode}, AdminGrant=${json.users.proBySource.adminGrant || 0}`);
    console.log(`Codes      : issued=${json.redeemCodes.totalCodes}, revoked=${json.redeemCodes.revokedCodes}, redeemed=${json.redeemCodes.totalRedeemed}/${json.redeemCodes.totalCapacity}`);
    console.log(`Translate  : globalToday=${json.todayTranslate.globalCalls}/300, authUsers=${json.todayTranslate.authenticatedUsers}, authCalls=${json.todayTranslate.authenticatedCalls}`);
    if (json.translationCache) {
      console.log(`AI Cache   : entries=${json.translationCache.cachedEntries}, totalHits=${json.translationCache.totalHits}, savedAiCalls=${json.translationCache.savedAiCalls}`);
    }
    if (json.redeemCodes.batches?.length) {
      console.log("\nRecent Batches:");
      for (const b of json.redeemCodes.batches) {
        console.log(`  - ${b.batchName} [${b.planId}]: ${b.usedCount}/${b.capacity} used (${b.codeCount} codes, ${b.revokedCount} revoked)`);
      }
    }
    console.log("");
    return;
  }

  if (cmd === "codes") {
    const params = new URLSearchParams();
    if (args.batch) params.set("batch", String(args.batch));
    if (args.status) params.set("status", String(args.status));
    if (args.limit) params.set("limit", String(args.limit));
    const qs = params.toString() ? `?${params.toString()}` : "";

    const { status, json } = await signedAdminRequest({
      baseUrl,
      method: "GET",
      pathname: "/v1/billing/admin/codes",
      queryString: qs,
      adminSecret
    });
    if (status !== 200) {
      console.error(`HTTP ${status}:`, JSON.stringify(json, null, 2));
      process.exit(1);
    }
    console.log(`\n=== Redeem Codes (${envName} · ${json.count} rows) ===`);
    for (const c of json.codes || []) {
      const state = c.revoked ? "REVOKED" : c.remainingUses === 0 ? "EXHAUSTED" : "ACTIVE";
      console.log(`  - ${c.codePrefix}*** [${c.planId}] batch=${c.batchName} ${c.usedCount}/${c.maxUses} (${state}) created=${c.createdAt}`);
    }
    console.log("");
    return;
  }

  if (cmd === "generate") {
    const planId = String(args.plan || "pro_365d");
    const count = Number(args.count || 10);
    const maxUses = Number(args["max-uses"] || 1);
    const batchName = args.batch ? String(args.batch) : undefined;
    const expiresAt = args["expires-at"] ? String(args["expires-at"]) : undefined;

    const { status, json } = await signedAdminRequest({
      baseUrl,
      method: "POST",
      pathname: "/v1/billing/admin/codes/generate",
      bodyObj: { planId, count, maxUses, batchName, expiresAt },
      adminSecret
    });
    if (status !== 200) {
      console.error(`HTTP ${status}:`, JSON.stringify(json, null, 2));
      process.exit(1);
    }
    console.log(`Issued ${json.codes.length} code(s) for ${json.planId} (batch=${json.batchName}).`);
    if (args["csv-out"]) {
      const lines = ["code,plan_id,batch_name,max_uses,expires_at"];
      for (const code of json.codes) {
        lines.push(`${code},${json.planId},${json.batchName},${json.maxUses},${json.expiresAt || ""}`);
      }
      fs.writeFileSync(String(args["csv-out"]), `${lines.join("\n")}\n`, "utf8");
      console.log(`Saved plaintext CSV (DO NOT COMMIT TO GIT) -> ${args["csv-out"]}`);
    } else {
      for (const code of json.codes) console.log(code);
    }
    return;
  }

  if (cmd === "revoke") {
    const code = args.code ? String(args.code) : undefined;
    const batchName = args.batch ? String(args.batch) : undefined;
    if (!code && !batchName) {
      console.error("Pass --code PY-... or --batch <batch_name>.");
      process.exit(1);
    }
    const { status, json } = await signedAdminRequest({
      baseUrl,
      method: "POST",
      pathname: "/v1/billing/admin/codes/revoke",
      bodyObj: { code, batchName },
      adminSecret
    });
    if (status !== 200) {
      console.error(`HTTP ${status}:`, JSON.stringify(json, null, 2));
      process.exit(1);
    }
    console.log(`Revoked ${json.revokedCount} code(s) (target=${json.target}${json.batchName ? `, batch=${json.batchName}` : ""}).`);
    return;
  }

  if (cmd === "grant") {
    const username = args.username ? String(args.username) : undefined;
    const userId = args["user-id"] ? String(args["user-id"]) : undefined;
    if (!username && !userId) {
      console.error("Pass --username <username> or --user-id <id>.");
      process.exit(1);
    }
    const bodyObj = {
      username,
      userId,
      planId: args.plan ? String(args.plan) : undefined,
      durationDays: args.days ? Number(args.days) : undefined,
      isLifetime: Boolean(args.lifetime),
      reason: args.reason ? String(args.reason) : undefined
    };
    const { status, json } = await signedAdminRequest({
      baseUrl,
      method: "POST",
      pathname: "/v1/billing/admin/grant",
      bodyObj,
      adminSecret
    });
    if (status !== 200) {
      console.error(`HTTP ${status}:`, JSON.stringify(json, null, 2));
      process.exit(1);
    }
    console.log(
      `Granted ${json.grantedPlanId} to ${json.user.username} (${json.user.id}) · ` +
      `${json.isLifetime ? "LIFETIME" : `expiresAt=${json.entitlement.expiresAt}`} · tx=${json.transactionId}`
    );
    return;
  }

  console.error(`Unknown subcommand "${cmd}".`);
  printHelp();
  process.exit(1);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
