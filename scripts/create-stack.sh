#!/usr/bin/env bash
# =============================================================
# create-stack.sh — One-time provisioning of AWS resources
# =============================================================
# Creates:
#   1. S3 bucket (private, versioning enabled)
#   2. IAM role: spa-deploy-role
#   3. CloudFront Origin Access Control (OAC)
#   4. Applies S3 bucket policy for CloudFront OAC
#
# Run once per environment. Safe to re-run (checks existence first).
# =============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ -f "${ROOT_DIR}/.env" ]]; then
  set -a; source "${ROOT_DIR}/.env"; set +a
fi

: "${S3_BUCKET:?S3_BUCKET is not set}"
: "${AWS_REGION:?AWS_REGION is not set}"
: "${AWS_ACCOUNT_ID:?AWS_ACCOUNT_ID is not set}"

ROLE_NAME="spa-deploy-role"
OAC_NAME="spa-oac-${S3_BUCKET}"

echo ""
echo "======================================"
echo "  SPA Infrastructure Provisioning"
echo "======================================"
echo "  Account : ${AWS_ACCOUNT_ID}"
echo "  Region  : ${AWS_REGION}"
echo "  Bucket  : ${S3_BUCKET}"
echo "======================================"
echo ""

# -----------------------------------------------
# 1. S3 Bucket
# -----------------------------------------------
echo "[stack] Creating S3 bucket: ${S3_BUCKET}..."

if aws s3api head-bucket --bucket "${S3_BUCKET}" 2>/dev/null; then
  echo "[stack] Bucket already exists — skipping creation."
else
  aws s3api create-bucket \
    --bucket "${S3_BUCKET}" \
    --region "${AWS_REGION}" \
    $([ "${AWS_REGION}" != "us-east-1" ] && echo "--create-bucket-configuration LocationConstraint=${AWS_REGION}" || echo "")

  echo "[stack] Bucket created."
fi

# Block all public access
echo "[stack] Blocking public access..."
aws s3api put-public-access-block \
  --bucket "${S3_BUCKET}" \
  --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

# Enable versioning (supports rollback)
echo "[stack] Enabling versioning..."
aws s3api put-bucket-versioning \
  --bucket "${S3_BUCKET}" \
  --versioning-configuration Status=Enabled

echo "[stack] S3 bucket configured."

# -----------------------------------------------
# 2. IAM Role
# -----------------------------------------------
echo "[stack] Creating IAM role: ${ROLE_NAME}..."

# Substitute the real Jenkins role ARN into the trust policy
TRUST_POLICY=$(cat "${ROOT_DIR}/aws-iam/deploy-role-trust-policy.json" | \
  sed "s/123456789012/${AWS_ACCOUNT_ID}/g")

if aws iam get-role --role-name "${ROLE_NAME}" 2>/dev/null; then
  echo "[stack] Role already exists — updating trust policy."
  aws iam update-assume-role-policy \
    --role-name "${ROLE_NAME}" \
    --policy-document "${TRUST_POLICY}"
else
  aws iam create-role \
    --role-name "${ROLE_NAME}" \
    --assume-role-policy-document "${TRUST_POLICY}" \
    --description "Least-privilege role for SPA deployments to S3 + CloudFront"
  echo "[stack] Role created."
fi

# Attach/update inline permissions policy
echo "[stack] Attaching permissions policy..."
PERMISSIONS_POLICY=$(cat "${ROOT_DIR}/aws-iam/deploy-role-policy.json" | \
  sed "s/123456789012/${AWS_ACCOUNT_ID}/g" | \
  sed "s/my-app-production/${S3_BUCKET}/g")

aws iam put-role-policy \
  --role-name "${ROLE_NAME}" \
  --policy-name "spa-deploy-policy" \
  --policy-document "${PERMISSIONS_POLICY}"

ROLE_ARN=$(aws iam get-role --role-name "${ROLE_NAME}" --query 'Role.Arn' --output text)
echo "[stack] IAM role ready: ${ROLE_ARN}"

# -----------------------------------------------
# 3. CloudFront Origin Access Control
# -----------------------------------------------
echo "[stack] Creating CloudFront Origin Access Control..."

OAC_ID=$(aws cloudfront create-origin-access-control \
  --origin-access-control-config \
    "Name=${OAC_NAME},SigningProtocol=sigv4,SigningBehavior=always,OriginAccessControlOriginType=s3,Description=OAC for ${S3_BUCKET}" \
  --query 'OriginAccessControl.Id' \
  --output text 2>/dev/null || echo "")

if [[ -z "${OAC_ID}" ]]; then
  echo "[stack] OAC may already exist — fetching existing..."
  OAC_ID=$(aws cloudfront list-origin-access-controls \
    --query "OriginAccessControlList.Items[?Name=='${OAC_NAME}'].Id | [0]" \
    --output text)
fi

echo "[stack] OAC ID: ${OAC_ID}"

# -----------------------------------------------
# 4. S3 Bucket Policy for CloudFront OAC
# -----------------------------------------------
echo "[stack] Applying S3 bucket policy for CloudFront OAC..."
echo "[stack] NOTE: You must update bucket-policy.json with the real CF distribution ID"
echo "[stack]       after creating your CloudFront distribution."
echo ""

# -----------------------------------------------
# Output summary
# -----------------------------------------------
echo ""
echo "======================================"
echo "  Provisioning Complete"
echo "======================================"
echo "  S3 Bucket   : ${S3_BUCKET}"
echo "  Deploy Role : ${ROLE_ARN}"
echo "  OAC ID      : ${OAC_ID}"
echo ""
echo "  Next steps:"
echo "  1. Create CloudFront distribution using aws-cloudfront/distribution-config.json"
echo "     (set OAC_ID above as originAccessControlId)"
echo "  2. Note the Distribution ID and Domain Name from the output"
echo "  3. Update bucket-policy.json with the real Distribution ID"
echo "  4. Apply bucket policy: aws s3api put-bucket-policy --bucket ${S3_BUCKET} --policy file://aws-s3/bucket-policy.json"
echo "  5. Add Jenkins credentials:"
echo "       production-deploy-role-arn = ${ROLE_ARN}"
echo "       production-s3-bucket       = ${S3_BUCKET}"
echo "       production-cf-distribution-id = <from CloudFront output>"
echo "======================================"
