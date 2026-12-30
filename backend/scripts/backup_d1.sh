#!/usr/bin/env bash
set -euo pipefail
umask 077

# Safe D1 backup helper before schema migrations or deploys.
# - Production ALWAYS requires BACKUP_ENCRYPTION_PASSPHRASE.
# - Dev in CI (CI=true) or when REQUIRE_ENCRYPTED_BACKUP=true ALSO requires
#   BACKUP_ENCRYPTION_PASSPHRASE; plaintext SQL is never kept or uploaded.
# - Encrypts with AES-256-CBC (PBKDF2, 600k iterations), writes SHA-256 sidecar,
#   verifies checksum + byte-for-byte decryption match + isolated temp-SQLite
#   restore drill, and removes all plaintext/temp artifacts immediately.
#
# Usage:
#   BACKUP_ENCRYPTION_PASSPHRASE="..." ./backend/scripts/backup_d1.sh dev
#   BACKUP_ENCRYPTION_PASSPHRASE="..." ./backend/scripts/backup_d1.sh production
#   BACKUP_ENCRYPTION_PASSPHRASE="..." ./backend/scripts/backup_d1.sh dev --from-file /path/to/dump.sql

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

TARGET_ENV="${1:-dev}"
SOURCE_SQL_FILE=""
if [ "${2:-}" = "--from-file" ] && [ -n "${3:-}" ]; then
  SOURCE_SQL_FILE="$3"
fi

TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_DIR="${BACKUP_OUT_DIR:-${BACKEND_DIR}/backups}"
mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

MUST_ENCRYPT="false"
if [ "$TARGET_ENV" = "production" ]; then
  MUST_ENCRYPT="true"
  DB_NAME="pangyi-ru-dict"
  ENV_ARGS=(--env production)
else
  DB_NAME="pangyi-ru-dict-dev"
  ENV_ARGS=()
  if [ "${CI:-false}" = "true" ] || [ "${REQUIRE_ENCRYPTED_BACKUP:-false}" = "true" ]; then
    MUST_ENCRYPT="true"
  fi
fi

if [ "$MUST_ENCRYPT" = "true" ] && [ -z "${BACKUP_ENCRYPTION_PASSPHRASE:-}" ]; then
  echo "ERROR: BACKUP_ENCRYPTION_PASSPHRASE is mandatory for ${TARGET_ENV} D1 backup. Aborting." >&2
  exit 1
fi

SQL_FILE="${OUT_DIR}/${DB_NAME}-${TIMESTAMP}.sql"
DECRYPT_TMP="$(mktemp)"
RESTORE_DB_TMP="$(mktemp)"
chmod 600 "$DECRYPT_TMP" "$RESTORE_DB_TMP"
cleanup() {
  rm -f -- "$SQL_FILE" "$DECRYPT_TMP" "$RESTORE_DB_TMP"
}
trap cleanup EXIT

if [ -n "$SOURCE_SQL_FILE" ]; then
  test -s "$SOURCE_SQL_FILE"
  cp -- "$SOURCE_SQL_FILE" "$SQL_FILE"
else
  echo "Exporting remote D1 database '${DB_NAME}' (${TARGET_ENV})..."
  (
    cd "$BACKEND_DIR"
    npx --yes wrangler@4 d1 export "${DB_NAME}" --remote "${ENV_ARGS[@]}" --output="${SQL_FILE}"
  )
fi
test -s "$SQL_FILE"
chmod 600 "$SQL_FILE"

if [ -n "${BACKUP_ENCRYPTION_PASSPHRASE:-}" ]; then
  ENC_FILE="${SQL_FILE}.enc"
  openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt \
    -in "$SQL_FILE" -out "$ENC_FILE" -pass env:BACKUP_ENCRYPTION_PASSPHRASE
  chmod 600 "$ENC_FILE"

  (
    cd "$OUT_DIR"
    sha256sum "$(basename "$ENC_FILE")" > "$(basename "$ENC_FILE").sha256"
    sha256sum -c "$(basename "$ENC_FILE").sha256"
  )
  chmod 600 "${ENC_FILE}.sha256"

  # 1. Decrypt to isolated temp file and verify exact byte-for-byte parity
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 \
    -in "$ENC_FILE" -out "$DECRYPT_TMP" -pass env:BACKUP_ENCRYPTION_PASSPHRASE
  if ! cmp -s "$SQL_FILE" "$DECRYPT_TMP"; then
    echo "ERROR: Decrypted backup does not match exported SQL byte-for-byte." >&2
    rm -f -- "$ENC_FILE" "${ENC_FILE}.sha256"
    exit 1
  fi

  # Remove plaintext SQL immediately after parity verification
  rm -f -- "$SQL_FILE"

  # 2. Isolated temporary SQLite restore verification drill
  RESTORE_SUMMARY=$(python3 - "$DECRYPT_TMP" "$RESTORE_DB_TMP" <<'PY'
import sqlite3, sys
sql_path, db_path = sys.argv[1], sys.argv[2]
with open(sql_path, "r", encoding="utf-8") as f:
    script = f.read()
if not script.strip():
    raise SystemExit("Empty decrypted SQL script")
conn = sqlite3.connect(db_path)
try:
    conn.executescript(script)
    integrity = conn.execute("PRAGMA integrity_check").fetchone()[0]
    if integrity != "ok":
        raise SystemExit(f"SQLite integrity_check failed: {integrity}")
    tables = [
        r[0] for r in conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
        ).fetchall()
    ]
    if len(tables) < 1:
        raise SystemExit("Restored temp DB has 0 user tables")
    print(f"tables={len(tables)} integrity={integrity}")
finally:
    conn.close()
PY
  )

  DECRYPT_BYTES=$(wc -c < "$DECRYPT_TMP" | tr -d ' ')
  ls -lh "$ENC_FILE" "${ENC_FILE}.sha256"
  echo "Encrypted backup verified & temp-DB restore drill passed (${DECRYPT_BYTES} bytes, ${RESTORE_SUMMARY}): ${ENC_FILE}"
else
  # Local non-CI dev convenience only (never used in CI or production)
  trap 'rm -f -- "$DECRYPT_TMP" "$RESTORE_DB_TMP"' EXIT
  echo "WARNING: BACKUP_ENCRYPTION_PASSPHRASE is not set; local dev backup remains unencrypted SQL (DO NOT upload to public artifacts)." >&2
  ls -lh "$SQL_FILE"
  echo "Local dev backup complete: ${SQL_FILE}"
fi
