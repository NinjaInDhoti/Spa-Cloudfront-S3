# AWS S3 Configuration

## Bucket Setup

The S3 bucket stores the compiled SPA static files. It is **fully private** — no public access of any kind. CloudFront accesses it exclusively via Origin Access Control (OAC).

---

## Configuration Applied

| Setting | Value | Reason |
|---|---|---|
| Block Public Access | All 4 settings ON | No direct public access — CloudFront only |
| Versioning | Enabled | Supports rollback via S3 version history |
| Encryption | SSE-S3 (default) | At-rest encryption at no extra cost |
| CORS | See `cors.json` | Required only for direct S3 asset access patterns |
| Bucket Policy | See `bucket-policy.json` | Grants CloudFront OAC `s3:GetObject`; denies non-HTTPS |

---

## Apply Configuration

```bash
# Set bucket name
BUCKET=my-app-production
REGION=us-east-1

# Block all public access
aws s3api put-public-access-block \
  --bucket $BUCKET \
  --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket $BUCKET \
  --versioning-configuration Status=Enabled

# Apply bucket policy (after creating CloudFront distribution)
aws s3api put-bucket-policy \
  --bucket $BUCKET \
  --policy file://aws-s3/bucket-policy.json

# Apply CORS (optional)
aws s3api put-bucket-cors \
  --bucket $BUCKET \
  --cors-configuration file://aws-s3/cors.json
```

---

## Cache-Control Strategy

| File type | Cache-Control header | Reason |
|---|---|---|
| `index.html` | `no-cache, no-store, must-revalidate` | Entry point — must always be fresh |
| `*.js`, `*.css` (hashed) | `public, max-age=31536000, immutable` | Content-hashed — safe to cache 1 year |
| Images, fonts (hashed) | `public, max-age=31536000, immutable` | Same as above |
| `*.map` | Not uploaded (excluded) | Source maps are optional and separate |

This strategy ensures zero stale-content issues after deployment while maximising cache efficiency.
