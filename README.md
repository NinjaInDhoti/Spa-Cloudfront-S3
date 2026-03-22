# SPA Deployment — S3 + CloudFront Infrastructure

Production-ready infrastructure configuration for deploying a Single Page Application (React / Vue / Angular) to AWS S3 + CloudFront with full CI/CD via Jenkins.

---

## Repository Structure

```
spa-cloudfront-infra/
├── README.md
├── .env.example                        # Environment variable template
├── .github/
│   └── workflows/
│       └── validate.yml                # GitHub Actions: lint & validate configs
├── aws-iam/
│   ├── README.md
│   ├── deploy-role-trust-policy.json   # Trust policy for Jenkins deploy role
│   ├── deploy-role-policy.json         # IAM permissions for S3 + CloudFront
│   ├── oidc-github-role-policy.json    # Optional: GitHub Actions OIDC role
│   └── cloudfront-oac-policy.json      # S3 bucket policy for CloudFront OAC
├── aws-s3/
│   ├── README.md
│   ├── bucket-policy.json              # S3 bucket resource policy
│   └── cors.json                       # CORS configuration for the bucket
├── aws-cloudfront/
│   ├── README.md
│   ├── distribution-config.json        # Full CloudFront distribution config
│   └── cache-policy.json               # Custom cache policy definition
├── jenkins/
│   ├── README.md
│   ├── Jenkinsfile                     # Main declarative pipeline
│   ├── Jenkinsfile.rollback            # Rollback pipeline
│   └── shared-library/
│       └── vars/
│           ├── deployToS3.groovy       # Shared step: sync build to S3
│           └── invalidateCache.groovy  # Shared step: CloudFront invalidation
└── scripts/
    ├── README.md
    ├── deploy.sh                       # Manual / local deploy script
    ├── rollback.sh                     # Restore previous deployment
    ├── create-stack.sh                 # One-time AWS resource provisioning
    └── validate-env.sh                 # Pre-deploy environment check
```

---

## Quick Start

### Prerequisites

- AWS CLI v2 configured (`aws configure`)
- Jenkins with AWS credentials plugin installed
- Node.js 18+ for SPA build
- An existing SPA project (React / Vue / Angular)

### One-time Setup

```bash
# 1. Clone this repo
git clone https://github.com/your-org/spa-cloudfront-infra.git
cd spa-cloudfront-infra

# 2. Copy and fill environment variables
cp .env.example .env
# Edit .env with your values

# 3. Provision AWS resources (S3 bucket, CloudFront, IAM role)
chmod +x scripts/create-stack.sh
./scripts/create-stack.sh

# 4. Note the CloudFront Distribution ID and S3 bucket name from output
# Add these to your Jenkins credentials store
```

### Manual Deploy

```bash
chmod +x scripts/deploy.sh
./scripts/deploy.sh
```

---

## Environment Variables

| Variable | Description | Example |
|---|---|---|
| `AWS_REGION` | AWS region for S3 | `us-east-1` |
| `S3_BUCKET` | Deployment bucket name | `my-app-production` |
| `CF_DISTRIBUTION_ID` | CloudFront distribution ID | `EXXXXXXXXX` |
| `BUILD_DIR` | SPA build output folder | `./build` or `./dist` |
| `APP_ENV` | Environment tag | `production` |
| `DEPLOY_ROLE_ARN` | IAM role ARN for deployments | `arn:aws:iam::123456789012:role/spa-deploy-role` |

---

## IAM Roles Overview

| Role | Purpose | Used By |
|---|---|---|
| `spa-deploy-role` | S3 sync + CloudFront invalidation | Jenkins, GitHub Actions |
| `cloudfront-oac` | CloudFront reads from private S3 | CloudFront service |

See [`aws-iam/README.md`](aws-iam/README.md) for full setup instructions.

---

## Pipeline Overview

The Jenkins pipeline runs on every push to `main`:

```
Checkout → Install → Test → Build → Deploy to S3 → Invalidate CloudFront → Notify
```

See [`jenkins/README.md`](jenkins/README.md) for configuration details.

---

## Security Notes

- S3 bucket is **private** — no public access. CloudFront accesses it via Origin Access Control (OAC).
- All traffic is HTTPS-only. HTTP redirects to HTTPS at the CloudFront layer.
- AWS Shield Standard is automatically active on CloudFront (no configuration needed).
- IAM role follows least-privilege — only the exact permissions required for deployment.
- Credentials are never stored in this repository. Use Jenkins credentials store or AWS SSM Parameter Store.
