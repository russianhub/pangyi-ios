#!/usr/bin/env node
/**
 * Database Schema Compatibility Checker & Safe Additive Migrator
 *
 * Inspects a SQLite/D1 database against the required Pangyi v2 schema (accounts,
 * Trans-Siberian Arena, leaderboard, and Sync v2 snapshots) and emits or applies
 * idempotent additive ALTER TABLE / CREATE TABLE statements without touching existing data.
 */
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));

export const REQUIRED_COLUMNS = {
  users: [
    { name: "id", alterSql: null },
    { name: "username", alterSql: null },
    { name: "display_name", alterSql: null },
    { name: "password_hash", alterSql: null },
    { name: "password_salt", alterSql: null },
    { name: "platform", alterSql: "ALTER TABLE users ADD COLUMN platform TEXT NOT NULL DEFAULT 'ios'" },
    { name: "email", alterSql: "ALTER TABLE users ADD COLUMN email TEXT" },
    { name: "email_lower", alterSql: "ALTER TABLE users ADD COLUMN email_lower TEXT" },
    { name: "avatar_id", alterSql: "ALTER TABLE users ADD COLUMN avatar_id TEXT NOT NULL DEFAULT 'matryoshka'" },
    { name: "study_goal", alterSql: "ALTER TABLE users ADD COLUMN study_goal TEXT NOT NULL DEFAULT 'cet4'" },
    { name: "motto_ru", alterSql: "ALTER TABLE users ADD COLUMN motto_ru TEXT NOT NULL DEFAULT 'Терпе́ние и труд всё перетру́т'" },
    { name: "is_anonymous_on_board", alterSql: "ALTER TABLE users ADD COLUMN is_anonymous_on_board INTEGER NOT NULL DEFAULT 1" },
    { name: "leaderboard_public", alterSql: "ALTER TABLE users ADD COLUMN leaderboard_public INTEGER NOT NULL DEFAULT 0" },
    { name: "leaderboard_public_updated_at", alterSql: "ALTER TABLE users ADD COLUMN leaderboard_public_updated_at TEXT" },
    { name: "current_activity", alterSql: "ALTER TABLE users ADD COLUMN current_activity TEXT NOT NULL DEFAULT 'idle'" },
    { name: "last_active_at", alterSql: "ALTER TABLE users ADD COLUMN last_active_at TEXT" },
    { name: "cheers_received", alterSql: "ALTER TABLE users ADD COLUMN cheers_received INTEGER NOT NULL DEFAULT 0" },
    { name: "created_at", alterSql: null },
    { name: "updated_at", alterSql: null }
  ],
  user_sync_snapshots: [
    { name: "user_id", alterSql: null },
    { name: "payload_json", alterSql: null },
    { name: "schema_version", alterSql: "ALTER TABLE user_sync_snapshots ADD COLUMN schema_version INTEGER NOT NULL DEFAULT 2" },
    { name: "platform", alterSql: "ALTER TABLE user_sync_snapshots ADD COLUMN platform TEXT NOT NULL DEFAULT 'unknown'" },
    { name: "updated_at", alterSql: null },
    { name: "revision", alterSql: "ALTER TABLE user_sync_snapshots ADD COLUMN revision INTEGER NOT NULL DEFAULT 1" },
    { name: "idempotency_key", alterSql: "ALTER TABLE user_sync_snapshots ADD COLUMN idempotency_key TEXT" },
    { name: "device_id", alterSql: "ALTER TABLE user_sync_snapshots ADD COLUMN device_id TEXT" },
    { name: "client_updated_at", alterSql: "ALTER TABLE user_sync_snapshots ADD COLUMN client_updated_at TEXT" }
  ],
  leaderboard_scores: [
    { name: "user_id", alterSql: null },
    { name: "display_name", alterSql: null },
    { name: "platform", alterSql: "ALTER TABLE leaderboard_scores ADD COLUMN platform TEXT NOT NULL DEFAULT 'unknown'" },
    { name: "score", alterSql: null },
    { name: "saved_words", alterSql: null },
    { name: "check_in_days", alterSql: null },
    { name: "streak_days", alterSql: null },
    { name: "updated_at", alterSql: null }
  ],
  study_time_daily: [
    { name: "user_id", alterSql: null },
    { name: "day_utc", alterSql: null },
    { name: "focus_seconds", alterSql: null },
    { name: "sessions_count", alterSql: null },
    { name: "words_reviewed", alterSql: null },
    { name: "last_activity", alterSql: null },
    { name: "first_active_hour_utc", alterSql: null },
    { name: "last_active_hour_utc", alterSql: null },
    { name: "updated_at", alterSql: null }
  ],
  study_cheers: [
    { name: "id", alterSql: null },
    { name: "from_user_id", alterSql: null },
    { name: "to_user_id", alterSql: null },
    { name: "day_utc", alterSql: null },
    { name: "cheer_type", alterSql: null },
    { name: "created_at", alterSql: null }
  ],
  user_entitlements: [
    { name: "user_id", alterSql: null },
    { name: "tier", alterSql: null },
    { name: "plan_id", alterSql: null },
    { name: "source", alterSql: null },
    { name: "status", alterSql: null },
    { name: "is_lifetime", alterSql: null },
    { name: "expires_at", alterSql: null },
    { name: "original_transaction_id", alterSql: null },
    { name: "latest_transaction_id", alterSql: null },
    { name: "updated_at", alterSql: null }
  ],
  redeem_codes: [
    { name: "code_hash", alterSql: null },
    { name: "code_prefix", alterSql: null },
    { name: "plan_id", alterSql: null },
    { name: "duration_days", alterSql: null },
    { name: "is_lifetime", alterSql: null },
    { name: "batch_name", alterSql: null },
    { name: "max_uses", alterSql: null },
    { name: "used_count", alterSql: null },
    { name: "expires_at", alterSql: null },
    { name: "revoked", alterSql: null },
    { name: "created_at", alterSql: null }
  ],
  redeem_redemptions: [
    { name: "id", alterSql: null },
    { name: "code_hash", alterSql: null },
    { name: "user_id", alterSql: null },
    { name: "platform", alterSql: null },
    { name: "plan_id", alterSql: null },
    { name: "redeemed_at", alterSql: null }
  ],
  entitlement_transactions: [
    { name: "transaction_id", alterSql: null },
    { name: "original_transaction_id", alterSql: null },
    { name: "user_id", alterSql: null },
    { name: "platform", alterSql: null },
    { name: "product_id", alterSql: null },
    { name: "environment", alterSql: null },
    { name: "purchased_at", alterSql: null },
    { name: "expires_at", alterSql: null },
    { name: "revoked_at", alterSql: null },
    { name: "raw_jws_sha256", alterSql: null },
    { name: "created_at", alterSql: null }
  ],
  user_daily_usage: [
    { name: "user_id", alterSql: null },
    { name: "day_utc", alterSql: null },
    { name: "endpoint", alterSql: null },
    { name: "count", alterSql: null }
  ],
  translation_cache: [
    { name: "cache_key", alterSql: null },
    { name: "source_lang", alterSql: null },
    { name: "target_lang", alterSql: null },
    { name: "translation", alterSql: null },
    { name: "hit_count", alterSql: null },
    { name: "updated_at", alterSql: null }
  ]
};

export function auditAndMigrateSqlite(db, { apply = false } = {}) {
  const tables = new Set(
    db.prepare("SELECT name FROM sqlite_master WHERE type = 'table'").all().map((r) => r.name)
  );
  const missingTables = [];
  const missingColumns = [];
  const plannedStatements = [];

  for (const [table, cols] of Object.entries(REQUIRED_COLUMNS)) {
    if (!tables.has(table)) {
      missingTables.push(table);
      continue;
    }
    const existing = new Set(
      db.prepare(`PRAGMA table_info(${table})`).all().map((r) => r.name)
    );
    for (const col of cols) {
      if (!existing.has(col.name)) {
        missingColumns.push(`${table}.${col.name}`);
        if (col.alterSql) {
          plannedStatements.push(col.alterSql);
        }
      }
    }
  }

  if (apply) {
    // 1. Add missing columns to existing tables FIRST so indexes in schema.sql succeed
    for (const stmt of plannedStatements) {
      db.exec(stmt);
    }
    // 2. Create any missing tables & indexes idempotently
    if (missingTables.length > 0) {
      const schemaSql = readFileSync(resolve(__dirname, "../schema.sql"), "utf8");
      db.exec(schemaSql);
    }
    db.exec("CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email_lower ON users(email_lower) WHERE email_lower IS NOT NULL;");
    db.exec("CREATE INDEX IF NOT EXISTS idx_users_study_goal ON users(study_goal);");
    db.exec("CREATE INDEX IF NOT EXISTS idx_users_leaderboard_public ON users(leaderboard_public, is_anonymous_on_board);");
  }

  return {
    compatible: missingTables.length === 0 && missingColumns.length === 0,
    missingTables,
    missingColumns,
    plannedStatements
  };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const targetPath = process.argv[2] || ":memory:";
  const apply = process.argv.includes("--apply");
  const db = new DatabaseSync(targetPath);
  if (targetPath === ":memory:") {
    db.exec(readFileSync(resolve(__dirname, "../schema.sql"), "utf8"));
  }
  const report = auditAndMigrateSqlite(db, { apply });
  console.log(JSON.stringify(report, null, 2));
  if (!report.compatible && !apply) {
    process.exitCode = 1;
  }
}
