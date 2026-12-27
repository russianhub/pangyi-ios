#!/usr/bin/env bash
set -euo pipefail
umask 077

# Safe D1 backup helper before schema migrations or production deploys.
# Never writes world-readable backups. When BACKUP_ENCRYPTION_PASSPHRASE is set,
# encrypts the SQL dump with AES-256-CBC (PBKDF2, 600k iterations), writes a
# SHA-256 sidecar, and removes the plaintext SQL file immediately.
#
# Usage:
#   ./backend/scripts/backup_d1.sh dev
#   BACKUP_ENCRYPTION_PASSPHRASE="..." ./backend/scripts/backup_d1.sh production

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

TARGET_ENV="${1:-dev}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_DIR="${BACKEND_DIR}/backups"
mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

if [ "$TARGET_ENV" = "production" ]; then
  DB_NAME="pangyi-ru-dict"
  ENV_ARGS=(--env production)
else
  DB_NAME="pangyi-ru-dict-dev"
  ENV_ARGS=()
fi

SQL_FILE="${OUT_DIR}/${DB_NAME}-${TIMESTAMP}.sql"
echo "Exporting remote D1 database '${DB_NAME}' (${TARGET_ENV})..."
(
  cd "$BACKEND_DIR"
  npx --yes wrangler@4 d1 export "${DB_NAME}" --remote "${ENV_ARGS[@]}" --output="${SQL_FILE}"
)
chmod 600 "$SQL_FILE"

if [ -n "${BACKUP_ENCRYPTION_PASSPHRASE:-}" ]; then
  ENC_FILE="${SQL_FILE}.enc"
  openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt \
    -in "$SQL_FILE" -out "$ENC_FILE" -pass env:BACKUP_ENCRYPTION_PASSPHRASE
  chmod 600 "$ENC_FILE"
  rm -f -- "$SQL_FILE"
  (
    cd "$OUT_DIR"
    sha256sum "$(basename "$ENC_FILE")" > "$(basename "$ENC_FILE").sha256"
  )
  chmod 600 "${ENC_FILE}.sha256"
  ls -lh "$ENC_FILE" "${ENC_FILE}.sha256"
  echo "Encrypted backup complete: ${ENC_FILE} (plaintext removed)"
else
  echo "WARNING: BACKUP_ENCRYPTION_PASSPHRASE is not set; backup remains local unencrypted SQL (DO NOT upload to public artifacts)." >&2
  ls -lh "$SQL_FILE"
  echo "Local backup complete: ${SQL_FILE}"
fi
