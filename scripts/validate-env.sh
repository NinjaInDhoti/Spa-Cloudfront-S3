#!/usr/bin/env bash
# =============================================================
# validate-env.sh — Pre-deploy checks
# =============================================================
# Verifies all required tools and environment variables are
# present before a deployment starts. Called by Jenkinsfile.
# =============================================================

set -euo pipefail

ERRORS=0

check() {
  local label="$1"
  local cmd="$2"
  if eval "$cmd" &>/dev/null; then
    echo "  [OK]  ${label}"
  else
    echo "  [FAIL] ${label}"
    ERRORS=$((ERRORS + 1))
  fi
}

check_var() {
  local name="$1"
  if [[ -n "${!name:-}" ]]; then
    echo "  [OK]  \$${name} is set"
  else
    echo "  [FAIL] \$${name} is not set"
    ERRORS=$((ERRORS + 1))
  fi
}

echo ""
echo "=== Tool checks ==="
check "aws CLI installed"    "command -v aws"
check "node installed"       "command -v node"
check "npm installed"        "command -v npm"
check "curl installed"       "command -v curl"

echo ""
echo "=== AWS credential checks ==="
check "AWS credentials valid" "aws sts get-caller-identity"

echo ""
echo "=== Required environment variables ==="
check_var "S3_BUCKET"
check_var "CF_DISTRIBUTION_ID"
check_var "AWS_REGION"
check_var "BUILD_DIR"

echo ""
if [[ $ERRORS -gt 0 ]]; then
  echo "Validation FAILED with ${ERRORS} error(s). Fix the above before deploying."
  exit 1
else
  echo "All checks passed."
fi
