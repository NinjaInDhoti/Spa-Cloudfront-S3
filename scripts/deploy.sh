#!/usr/bin/env bash
# =============================================================
# deploy.sh — Manual / local SPA deployment to S3 + CloudFront
# =============================================================
# Usage:
#   ./scripts/deploy.sh                     # uses .env defaults
#   APP_ENV=staging ./scripts/deploy.sh     # override environment
# =============================================================

set -euo pipefail

# -----------------------------------------------
# Load environment variables
# -----------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ -f "${ROOT_DIR}/.env" ]]; then
  set -a
  source "${ROOT_DIR}/.env"
  set +a
  echo "[deploy] Loaded .env"
else
  echo "[deploy] Warning: .env not found — relying on exported environment variables"
fi

# -----------------------------------------------
# Required variable validation
# -----------------------------------------------
: "${S3_BUCKET:?S3_BUCKET is not set}"
: "${CF_DISTRIBUTION_ID:?CF_DISTRIBUTION_ID is not set}"
: "${AWS_REGION:?AWS_REGION is not set}"
: "${BUILD_DIR:?BUILD_DIR is not set}"

BUILD_PATH="${ROOT_DIR}/${BUILD_DIR}"

if [[ ! -d "${BUILD_PATH}" ]]; then
  echo "[deploy] Error: build directory not found at ${BUILD_PATH}"
  echo "[deploy] Run 'npm run build' first."
  exit 1
fi

echo ""
echo "==========================="
echo "  SPA Deployment"
echo "==========================="
echo "  Bucket     : s3://${S3_BUCKET}"
echo "  Distribution: ${CF_DISTRIBUTION_ID}"
echo "  Region     : ${AWS_REGION}"
echo "  Build dir  : ${BUILD_PATH}"
echo "==========================="
echo ""

# -----------------------------------------------
# Optional: assume deploy role if ARN is provided
# -----------------------------------------------
if [[ -n "${DEPLOY_ROLE_ARN:-}" ]]; then
  echo "[deploy] Assuming role: ${DEPLOY_ROLE_ARN}"
  CREDS=$(aws sts assume-role \
    --role-arn "${DEPLOY_ROLE_ARN}" \
    --role-session-name "manual-deploy-$(date +%s)" \
    --duration-seconds "${DEPLOY_ROLE_SESSION_DURATION:-3600}" \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' \
    --output text)

  export AWS_ACCESS_KEY_ID=$(echo $CREDS | cut -d' ' -f1)
  export AWS_SECRET_ACCESS_KEY=$(echo $CREDS | cut -d' ' -f2)
  export AWS_SESSION_TOKEN=$(echo $CREDS | cut -d' ' -f3)
  echo "[deploy] Role assumed successfully."
fi

# -----------------------------------------------
# Step 1: Sync hashed assets — long cache
# -----------------------------------------------
echo "[deploy] Step 1/3: Uploading hashed assets (1-year cache)..."

aws s3 sync "${BUILD_PATH}/" "s3://${S3_BUCKET}/" \
  --region "${AWS_REGION}" \
  --exclude "index.html" \
  --exclude "*.map" \
  --cache-control "public, max-age=31536000, immutable" \
  --delete \
  --no-progress

echo "[deploy] Hashed assets uploaded."

# -----------------------------------------------
# Step 2: Upload index.html — no-cache
# -----------------------------------------------
echo "[deploy] Step 2/3: Uploading index.html (no-cache)..."

aws s3 cp "${BUILD_PATH}/index.html" "s3://${S3_BUCKET}/index.html" \
  --region "${AWS_REGION}" \
  --cache-control "no-cache, no-store, must-revalidate" \
  --content-type "text/html; charset=utf-8"

echo "[deploy] index.html uploaded."

# -----------------------------------------------
# Step 3: Invalidate CloudFront cache
# -----------------------------------------------
echo "[deploy] Step 3/3: Invalidating CloudFront /index.html..."

INVALIDATION_ID=$(aws cloudfront create-invalidation \
  --distribution-id "${CF_DISTRIBUTION_ID}" \
  --paths "/index.html" \
  --query 'Invalidation.Id' \
  --output text)

echo "[deploy] Invalidation created: ${INVALIDATION_ID}"
echo "[deploy] Waiting for completion..."

aws cloudfront wait invalidation-completed \
  --distribution-id "${CF_DISTRIBUTION_ID}" \
  --id "${INVALIDATION_ID}"

echo ""
echo "==========================="
echo "  Deployment complete!"
echo "==========================="
