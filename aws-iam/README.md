# AWS IAM Configuration

## Overview

This directory contains all IAM policies for the SPA deployment infrastructure. The design follows the principle of **least privilege** — every role has exactly the permissions it needs, nothing more.

---

## Roles

### `spa-deploy-role`

The role Jenkins (or GitHub Actions) assumes to perform deployments.

**Permissions:**
- `s3:ListBucket`, `s3:GetBucketLocation` — on the deployment bucket
- `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` — on all objects in the bucket
- `cloudfront:CreateInvalidation`, `cloudfront:GetInvalidation` — on the specific distribution
- `cloudfront:GetDistribution`, `cloudfront:ListDistributions` — read-only, for smoke test

**What it cannot do:**
- Create or delete S3 buckets
- Modify CloudFront distribution settings
- Access any other AWS resource
- Act without being assumed via STS

---

## Setup Steps

### 1. Create the deploy role

```bash
# Create the role with trust policy
aws iam create-role \
  --role-name spa-deploy-role \
  --assume-role-policy-document file://aws-iam/deploy-role-trust-policy.json \
  --description "Least-privilege role for SPA deployments"

# Attach the permissions policy
aws iam put-role-policy \
  --role-name spa-deploy-role \
  --policy-name spa-deploy-policy \
  --policy-document file://aws-iam/deploy-role-policy.json
```

### 2. Verify the role

```bash
# Check the role exists and has the right trust policy
aws iam get-role --role-name spa-deploy-role

# Check the inline policy
aws iam get-role-policy \
  --role-name spa-deploy-role \
  --policy-name spa-deploy-policy
```

### 3. Test role assumption from Jenkins

```bash
# From your Jenkins server (must have the base credentials configured)
aws sts assume-role \
  --role-arn arn:aws:iam::123456789012:role/spa-deploy-role \
  --role-session-name test-session \
  --external-id spa-deploy-jenkins
```

---

## GitHub Actions OIDC (Alternative to Jenkins)

If you prefer GitHub Actions over Jenkins:

### 1. Create the OIDC provider (one-time per AWS account)

```bash
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

### 2. Create the OIDC-backed role

```bash
aws iam create-role \
  --role-name spa-github-deploy-role \
  --assume-role-policy-document file://aws-iam/oidc-github-role-policy.json

aws iam put-role-policy \
  --role-name spa-github-deploy-role \
  --policy-name spa-deploy-policy \
  --policy-document file://aws-iam/deploy-role-policy.json
```

### 3. Use in GitHub Actions workflow

```yaml
permissions:
  id-token: write
  contents: read

steps:
  - uses: aws-actions/configure-aws-credentials@v4
    with:
      role-to-assume: arn:aws:iam::123456789012:role/spa-github-deploy-role
      aws-region: us-east-1
```

No static credentials needed. The OIDC token is short-lived and scoped to your repository and branch.

---

## Security Checklist

- [ ] Trust policy uses `ExternalId` to prevent confused deputy attacks
- [ ] Permissions policy scoped to specific bucket ARN (not `arn:aws:s3:::*`)
- [ ] Permissions policy scoped to specific CloudFront distribution ARN
- [ ] `DenyNonHTTPS` statement in bucket policy enforces TLS for all S3 operations
- [ ] IAM role has no `iam:*` or `s3:CreateBucket` permissions
- [ ] Jenkins base credentials have only `sts:AssumeRole` — no direct AWS resource access
- [ ] Credentials are stored in Jenkins credentials store — not in environment variables or code
