import { execFileSync } from "node:child_process";
import { pathToFileURL } from "node:url";

/**
 * Generates idempotent SQL statements to backfill `billing_subscription_chains` from historical
 * `entitlement_transactions` rows without ever using `LIMIT 1` to randomly pick an owner:
 *   1) Quarantine any `original_transaction_id` owned by >1 distinct `user_id` into
 *      `billing_ownership_conflicts` (`status = 'pending_review'`, `reason = 'historical_multi_owner_conflict'`).
 *   2) Idempotently backfill strictly single-owner `original_transaction_id` chains (`COUNT(DISTINCT user_id) = 1`)
 *      that are NOT in pending conflict quarantine into `billing_subscription_chains`.
 */
export function buildBillingOwnershipBackfillSql() {
  return `
-- 1) Quarantine historical multi-owner original_transaction_id conflicts (never pick a random owner)
INSERT INTO billing_ownership_conflicts (
  provider,
  original_transaction_id,
  transaction_id,
  existing_owner_user_id,
  claiming_user_id,
  product_id,
  environment,
  reason,
  status,
  created_at
)
SELECT
  'app_store',
  t.original_transaction_id,
  MAX(t.transaction_id),
  grp.min_owner,
  t.user_id,
  MAX(t.product_id),
  MAX(t.environment),
  'historical_multi_owner_conflict',
  'pending_review',
  COALESCE(MAX(t.created_at), strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
FROM entitlement_transactions t
INNER JOIN (
  SELECT
    original_transaction_id,
    MIN(user_id) AS min_owner
  FROM entitlement_transactions
  WHERE original_transaction_id IS NOT NULL
    AND TRIM(original_transaction_id) != ''
  GROUP BY original_transaction_id
  HAVING COUNT(DISTINCT user_id) > 1
) grp ON grp.original_transaction_id = t.original_transaction_id
WHERE t.user_id != grp.min_owner
  AND NOT EXISTS (
    SELECT 1
    FROM billing_ownership_conflicts existing
    WHERE existing.provider = 'app_store'
      AND existing.original_transaction_id = t.original_transaction_id
      AND existing.existing_owner_user_id = grp.min_owner
      AND existing.claiming_user_id = t.user_id
      AND existing.reason = 'historical_multi_owner_conflict'
  )
GROUP BY t.original_transaction_id, grp.min_owner, t.user_id;

-- 2) Remove any accidentally pre-populated chain rows for newly quarantined historical multi-owner conflicts
DELETE FROM billing_subscription_chains
WHERE provider = 'app_store'
  AND original_transaction_id IN (
    SELECT original_transaction_id
    FROM billing_ownership_conflicts
    WHERE provider = 'app_store'
      AND status = 'pending_review'
      AND reason = 'historical_multi_owner_conflict'
  );

-- 3) Idempotently backfill strictly single-owner chains (COUNT(DISTINCT user_id) = 1)
INSERT OR IGNORE INTO billing_subscription_chains (
  provider,
  original_transaction_id,
  owner_user_id,
  latest_transaction_id,
  product_id,
  environment,
  created_at,
  updated_at
)
SELECT
  'app_store',
  latest.original_transaction_id,
  latest.user_id,
  latest.transaction_id,
  latest.product_id,
  latest.environment,
  single_owner.first_created_at,
  latest.created_at
FROM (
  SELECT
    original_transaction_id,
    MIN(user_id) AS owner_user_id,
    MIN(created_at) AS first_created_at,
    MAX(created_at || '|' || transaction_id) AS latest_sort_key
  FROM entitlement_transactions
  WHERE original_transaction_id IS NOT NULL
    AND TRIM(original_transaction_id) != ''
  GROUP BY original_transaction_id
  HAVING COUNT(DISTINCT user_id) = 1
) single_owner
INNER JOIN entitlement_transactions latest
  ON latest.original_transaction_id = single_owner.original_transaction_id
 AND latest.user_id = single_owner.owner_user_id
 AND (latest.created_at || '|' || latest.transaction_id) = single_owner.latest_sort_key
WHERE NOT EXISTS (
  SELECT 1
  FROM billing_ownership_conflicts c
  WHERE c.provider = 'app_store'
    AND c.original_transaction_id = latest.original_transaction_id
    AND c.status = 'pending_review'
);
`.trim();
}

function runCli() {
  const targetEnv = process.argv[2] === "production" ? "production" : "dev";
  const dbName = targetEnv === "production" ? "pangyi-ru-dict" : "pangyi-ru-dict-dev";
  const envArgs = targetEnv === "production" ? ["--env", "production"] : [];

  function runWrangler(args, captureJson = false) {
    const fullArgs = ["--yes", "wrangler@4", ...args];
    const out = execFileSync("npx", fullArgs, {
      encoding: "utf8",
      stdio: captureJson ? ["ignore", "pipe", "pipe"] : "inherit",
    });
    return captureJson ? out : "";
  }

  function getTableColumns(tableName) {
    const raw = runWrangler(
      ["d1", "execute", dbName, "--remote", ...envArgs, "--json", "--command", `PRAGMA table_info(${tableName});`],
      true
    );
    const start = raw.indexOf("[");
    if (start < 0) return new Set();
    const parsed = JSON.parse(raw.slice(start));
    const rows = parsed?.[0]?.results || [];
    return new Set(rows.map((r) => String(r.name || "").toLowerCase()));
  }

  function addMissingColumns(tableName, columnDefs) {
    const cols = getTableColumns(tableName);
    if (cols.size === 0) {
      console.log(`[migrate] Table '${tableName}' does not exist yet; schema.sql will create it.`);
      return;
    }
    for (const [colName, colDef] of columnDefs) {
      if (!cols.has(colName.toLowerCase())) {
        console.log(`[migrate] Adding missing column ${tableName}.${colName}...`);
        runWrangler([
          "d1", "execute", dbName, "--remote", ...envArgs, "--yes",
          "--command", `ALTER TABLE ${tableName} ADD COLUMN ${colName} ${colDef};`,
        ]);
      }
    }
  }

  console.log(`[migrate] Inspecting ${dbName} (${targetEnv}) for legacy compatibility...`);

  // 1. Safe additive columns on legacy `users`
  addMissingColumns("users", [
    ["email", "TEXT"],
    ["email_lower", "TEXT"],
    ["avatar_id", "TEXT NOT NULL DEFAULT 'matryoshka'"],
    ["study_goal", "TEXT NOT NULL DEFAULT 'cet4'"],
    ["motto_ru", "TEXT NOT NULL DEFAULT 'Терпе́ние и труд всё перетру́т'"],
    ["is_anonymous_on_board", "INTEGER NOT NULL DEFAULT 0"],
    ["current_activity", "TEXT NOT NULL DEFAULT 'idle'"],
    ["last_active_at", "TEXT"],
    ["cheers_received", "INTEGER NOT NULL DEFAULT 0"],
    ["leaderboard_public", "INTEGER NOT NULL DEFAULT 0"],
    ["leaderboard_public_updated_at", "TEXT"],
  ]);

  // 2. Safe additive Sync v2 metadata columns on legacy `user_sync_snapshots`
  addMissingColumns("user_sync_snapshots", [
    ["revision", "INTEGER NOT NULL DEFAULT 1"],
    ["idempotency_key", "TEXT"],
    ["device_id", "TEXT"],
    ["client_updated_at", "TEXT"],
  ]);

  // 3. Apply idempotent full schema (tables + indexes)
  console.log(`[migrate] Applying ./schema.sql to ${dbName} (${targetEnv})...`);
  runWrangler(["d1", "execute", dbName, "--remote", ...envArgs, "--yes", "--file=./schema.sql"]);

  // 4. Backfill single-owner historical billing chains and quarantine multi-owner conflicts
  console.log(`[migrate] Backfilling billing subscription ownership chains (quarantining historical conflicts)...`);
  runWrangler(["d1", "execute", dbName, "--remote", ...envArgs, "--yes", "--command", buildBillingOwnershipBackfillSql()]);

  console.log(`[migrate] Safe additive migration complete for ${dbName} (${targetEnv}).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runCli();
}
