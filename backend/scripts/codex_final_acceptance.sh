#!/usr/bin/env bash
set -euo pipefail

# Codex Final Acceptance Script (Run in Node 22+ environment)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "$ROOT_DIR"

echo "=== 1. Node Version ==="
node -v

echo "=== 2. Git Diff Check ==="
git diff --check

echo "=== 3. Sandbox Non-SQLite Suites ==="
node backend/scripts/run_sandbox_tests.mjs

echo "=== 4. Node 22+ SQLite Suites ==="
node --test \
  backend/tests/auth_arena.test.mjs \
  backend/tests/billing.test.mjs \
  backend/tests/leaderboard_privacy.test.mjs \
  backend/tests/unified_cross_platform.test.mjs \
  backend/tests/worker.test.mjs

echo "=== 5. Russian Morphology Eval (300 cases) ==="
if [ -f backend/scripts/eval_morphology.mjs ]; then
  node backend/scripts/eval_morphology.mjs
fi

echo "=== ALL CODEX NODE ACCEPTANCE CHECKS PASSED ==="
