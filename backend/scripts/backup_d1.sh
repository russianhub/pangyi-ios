#!/usr/bin/env bash
set -euo pipefail

# Safe D1 backup helper before schema migrations or production deploys.
# Usage:
#   ./backend/scripts/backup_d1.sh dev
#   ./backend/scripts/backup_d1.sh production

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

TARGET_ENV="${1:-dev}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_DIR="${BACKEND_DIR}/backups"
mkdir -p "$OUT_DIR"

if [ "$TARGET_ENV" = "production" ]; then
  DB_NAME="pangyi-ru-dict"
  ENV_ARGS=(--env production)
else
  DB_NAME="pangyi-ru-dict-dev"
  ENV_ARGS=()
fi

OUT_FILE="${OUT_DIR}/${DB_NAME}-${TIMESTAMP}.sql"
echo "Exporting remote D1 database '${DB_NAME}' (${TARGET_ENV}) to ${OUT_FILE}..."
(
  cd "$BACKEND_DIR"
  npx --yes wrangler@4 d1 export "${DB_NAME}" --remote "${ENV_ARGS[@]}" --output="${OUT_FILE}"
)
ls -lh "$OUT_FILE"
echo "Backup complete: ${OUT_FILE}"
