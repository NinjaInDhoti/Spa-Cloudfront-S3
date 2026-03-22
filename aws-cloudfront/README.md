# AWS CloudFront Configuration

## Distribution Setup

The CloudFront distribution is the entry point for all user traffic. It serves the SPA from the S3 origin via 600+ global edge locations.

---

## Key Settings

| Setting | Value | Reason |
|---|---|---|
| Origin | S3 bucket via OAC | Private bucket — no public S3 access |
| HTTP → HTTPS | Redirect | All traffic encrypted in transit |
| TLS version | TLSv1.2_2021 | Drops insecure TLS 1.0 / 1.1 |
| HTTP version | HTTP/2 + HTTP/3 | Better performance, multiplexing |
| Compression | Gzip + Brotli | Reduces transfer size ~70% for JS/CSS |
| Default root object | `index.html` | Serves the SPA on root `/` |
| 404 → 200 `/index.html` | Custom error response | React Router client-side routing |
| 403 → 200 `/index.html` | Custom error response | S3 returns 403 for missing keys with OAC |
| IPv6 | Enabled | Future-proof |
| Shield Standard | Automatic | DDoS protection at no extra cost |

---

## Create the Distribution

```bash
# First substitute your real values in distribution-config.json, then:
aws cloudfront create-distribution \
  --distribution-config file://aws-cloudfront/distribution-config.json \
  --query '[Distribution.Id, Distribution.DomainName]' \
  --output text
```

Note the Distribution ID and Domain Name from the output. You will need them for:
- The S3 bucket policy (`aws-s3/bucket-policy.json`)
- Jenkins credentials
- DNS configuration

---

## Create Custom Cache Policy

```bash
aws cloudfront create-cache-policy \
  --cache-policy-config file://aws-cloudfront/cache-policy.json \
  --query 'CachePolicy.Id' \
  --output text
```

Use the returned ID as `CachePolicyId` in `distribution-config.json` instead of the AWS Managed policy ID.

---

## DNS Configuration

Point your custom domain to CloudFront via Route 53 or your DNS provider.

**Route 53 (Alias record — recommended):**
```bash
# Replace with your Hosted Zone ID and CloudFront domain
aws route53 change-resource-record-sets \
  --hosted-zone-id ZXXXXXXXXXXXXX \
  --change-batch '{
    "Changes": [{
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "your-app.com",
        "Type": "A",
        "AliasTarget": {
          "HostedZoneId": "Z2FDTNDATAQYW2",
          "DNSName": "dXXXXXXXXXXXXXX.cloudfront.net",
          "EvaluateTargetHealth": false
        }
      }
    }]
  }'
```

Note: `Z2FDTNDATAQYW2` is the fixed Hosted Zone ID for all CloudFront distributions.

**Non-Route 53 DNS:**
```
CNAME  your-app.com  →  dXXXXXXXXXXXXXX.cloudfront.net
```
(CNAME cannot be used on apex domains — use ALIAS or ANAME record if your provider supports it.)

---

## Invalidation Reference

| Scenario | Paths to invalidate | Cost |
|---|---|---|
| Normal deploy | `/index.html` | 1 path (free tier: 1,000/month) |
| Cache bug / emergency | `/*` | 1 path (counts as 1) |
| Specific asset changed | `/static/js/main.abc123.js` | 1 path per file |

Invalidation pricing: first 1,000 paths/month free, then $0.005 per path.

```bash
# Normal deploy invalidation
aws cloudfront create-invalidation \
  --distribution-id EXXXXXXXXXXXXXXXXX \
  --paths "/index.html"

# Full invalidation (use sparingly)
aws cloudfront create-invalidation \
  --distribution-id EXXXXXXXXXXXXXXXXX \
  --paths "/*"
```
