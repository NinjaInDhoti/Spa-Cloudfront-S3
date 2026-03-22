#!/usr/bin/env bash
# =============================================================
# rollback.sh — Restore previous SPA deployment using S3 versioning
# =============================================================
# Fetches the previous version of index.html from S3 version
# history and re-uploads it, then invalidates CloudFront.
#
# Usage:
#   ./scripts/rollback.sh                      # auto previous version
#   VERSION_ID=abc123 ./scripts/rollback.sh    # specific S3 version ID
# =============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ -f "${ROOT_DIR}/.env" ]]; then
  set -a; source "${ROOT_DIR}/.env"; set +a
fi

: "${S3_BUCKET:?S3_BUCKET is not set}"
: "${CF_DISTRIBUTION_ID:?CF_DISTRIBUTION_ID is not set}"
: "${AWS_REGION:?AWS_REGION is not set}"

echo ""
echo "==========================="
echo "  SPA Rollback"
echo "==========================="

# -----------------------------------------------
# Find target version ID
# -----------------------------------------------
if [[ -n "${VERSION_ID:-}" ]]; then
  TARGET_VERSION_ID="${VERSION_ID}"
  echo "[rollback] Using specified version: ${TARGET_VERSION_ID}"
else
  echo "[rollback] Finding previous index.html version..."

  # List versions of index.html, sorted by date descending
  # Skip the first (current) version — take the second
  TARGET_VERSION_ID=$(aws s3api list-object-versions \
    --bucket "${S3_BUCKET}" \
    --prefix "index.html" \
    --region "${AWS_REGION}" \
    --query 'Versions | sort_by(@, &LastModified) | reverse(@) | [1].VersionId' \
    --output text)

  if [[ -z "${TARGET_VERSION_ID}" || "${TARGET_VERSION_ID}" == "None" ]]; then
    echo "[rollback] Error: No previous version found. Is S3 versioning enabled?"
    exit 1
  fi

  echo "[rollback] Previous version ID: ${TARGET_VERSION_ID}"
fi

# -----------------------------------------------
# Optional: assume deploy role
# -----------------------------------------------
if [[ -n "${DEPLOY_ROLE_ARN:-}" ]]; then
  echo "[rollback] Assuming deploy role..."
  CREDS=$(aws sts assume-role \
    --role-arn "${DEPLOY_ROLE_ARN}" \
    --role-session-name "rollback-$(date +%s)" \
    --duration-seconds 1800 \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' \
    --output text)
  export AWS_ACCESS_KEY_ID=$(echo $CREDS | cut -d' ' -f1)
  export AWS_SECRET_ACCESS_KEY=$(echo $CREDS | cut -d' ' -f2)
  export AWS_SESSION_TOKEN=$(echo $CREDS | cut -d' ' -f3)
fi

# -----------------------------------------------
# Download previous index.html from S3 version
# -----------------------------------------------
echo "[rollback] Downloading index.html version ${TARGET_VERSION_ID}..."
TEMP_DIR=$(mktemp -d)
trap "rm -rf ${TEMP_DIR}" EXIT

aws s3api get-object \
  --bucket "${S3_BUCKET}" \
  --key "index.html" \
  --version-id "${TARGET_VERSION_ID}" \
  --region "${AWS_REGION}" \
  "${TEMP_DIR}/index.html" > /dev/null

echo "[rollback] Downloaded. File size: $(wc -c < ${TEMP_DIR}/index.html) bytes"

# -----------------------------------------------
# Re-upload as current version
# -----------------------------------------------
echo "[rollback] Restoring index.html..."
aws s3 cp "${TEMP_DIR}/index.html" "s3://${S3_BUCKET}/index.html" \
  --region "${AWS_REGION}" \
  --cache-control "no-cache, no-store, must-revalidate" \
  --content-type "text/html; charset=utf-8"

echo "[rollback] index.html restored."

# -----------------------------------------------
# Invalidate CloudFront
# -----------------------------------------------
echo "[rollback] Invalidating CloudFront /index.html..."
INVALIDATION_ID=$(aws cloudfront create-invalidation \
  --distribution-id "${CF_DISTRIBUTION_ID}" \
  --paths "/index.html" \
  --query 'Invalidation.Id' \
  --output text)

echo "[rollback] Waiting for invalidation ${INVALIDATION_ID}..."
aws cloudfront wait invalidation-completed \
  --distribution-id "${CF_DISTRIBUTION_ID}" \
  --id "${INVALIDATION_ID}"

echo ""
echo "==========================="
echo "  Rollback complete!"
echo "  Restored version: ${TARGET_VERSION_ID}"
echo "==========================="
