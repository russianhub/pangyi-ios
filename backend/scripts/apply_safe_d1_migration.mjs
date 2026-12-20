import { execFileSync } from "node:child_process";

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
console.log(`[migrate] Safe additive migration complete for ${dbName} (${targetEnv}).`);
