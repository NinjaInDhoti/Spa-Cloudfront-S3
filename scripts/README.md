# Scripts

| Script | Purpose | When to use |
|---|---|---|
| `create-stack.sh` | Provisions S3, IAM role, and CloudFront OAC | Once per environment |
| `deploy.sh` | Manual deploy: S3 sync + CF invalidation | Local testing / hotfixes |
| `rollback.sh` | Restores previous `index.html` from S3 versions | Emergency rollback |
| `validate-env.sh` | Checks tools and env vars before deploy | Called automatically by Jenkinsfile |

---

## Make scripts executable

```bash
chmod +x scripts/*.sh
```

## Usage Examples

```bash
# Full one-time setup
./scripts/create-stack.sh

# Manual deploy (reads from .env)
./scripts/deploy.sh

# Rollback to previous version
./scripts/rollback.sh

# Validate environment before deploying
./scripts/validate-env.sh
```
