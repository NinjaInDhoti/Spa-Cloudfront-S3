# Jenkins Pipeline

## Prerequisites

### Jenkins Plugins Required
| Plugin | Purpose |
|---|---|
| Pipeline | Declarative pipeline support |
| AWS Steps | `withAWS` step for credential binding |
| Amazon Web Services SDK | AWS CLI integration |
| Copy Artifact | Used by rollback pipeline |
| HTML Publisher | Test coverage reports |
| Slack Notification | Deployment notifications |
| Credentials Binding | Secure secret injection |

Install via: Manage Jenkins → Plugin Manager → Available

---

## Credentials to Configure

Go to **Manage Jenkins → Credentials → Global** and add:

| Credential ID | Type | Value |
|---|---|---|
| `aws-jenkins-base-credentials` | AWS Credentials | Access key/secret for the Jenkins base role (not the deploy role) |
| `production-deploy-role-arn` | Secret text | `arn:aws:iam::123456789012:role/spa-deploy-role` |
| `production-s3-bucket` | Secret text | `my-app-production` |
| `production-cf-distribution-id` | Secret text | `EXXXXXXXXXXXXXXXXX` |
| `staging-deploy-role-arn` | Secret text | `arn:aws:iam::123456789012:role/spa-deploy-role-staging` |
| `staging-s3-bucket` | Secret text | `my-app-staging` |
| `staging-cf-distribution-id` | Secret text | `EYYYYYYYYYYYYYYYYYY` |
| `slack-webhook-url` | Secret text | `https://hooks.slack.com/services/...` |

---

## Pipeline Setup

1. Create a new **Pipeline** job in Jenkins
2. Set **Pipeline definition** to `Pipeline script from SCM`
3. Set **SCM** to Git with your repository URL
4. Set **Script Path** to `jenkins/Jenkinsfile`
5. Enable **Build Triggers**: GitHub hook trigger or Poll SCM

For the rollback pipeline, create a second job pointing to `jenkins/Jenkinsfile.rollback`.

---

## Shared Library Setup (Optional)

To use `deployToS3` and `invalidateCache` as shared steps:

1. Go to **Manage Jenkins → Configure System → Global Pipeline Libraries**
2. Add a library:
   - Name: `spa-deploy-lib`
   - Source: This repository, path `jenkins/shared-library`
3. In your custom Jenkinsfile, load it:
   ```groovy
   @Library('spa-deploy-lib') _
   
   pipeline {
     stages {
       stage('Deploy') {
         steps {
           deployToS3(bucket: env.S3_BUCKET, buildDir: 'build', region: 'us-east-1')
           invalidateCache(distributionId: env.CF_DISTRIBUTION_ID)
         }
       }
     }
   }
   ```

---

## Pipeline Stages

```
Checkout → Validate Env → Install → Test → Build → Assume Role → S3 Sync → CF Invalidate → Smoke Test → Notify
```

| Stage | What it does |
|---|---|
| Checkout | Clones repo, captures short commit SHA |
| Validate Environment | Checks AWS CLI, Node, required env vars |
| Install Dependencies | `npm ci` — reproducible install |
| Test | Jest with coverage; skippable via parameter |
| Build SPA | `npm run build` — outputs to `./build` |
| Assume AWS Deploy Role | STS `assume-role` — scoped 1-hour session |
| Deploy to S3 | Hashed assets (1yr cache) + index.html (no-cache) |
| Invalidate CloudFront | Invalidates `/index.html` only (cost-efficient) |
| Smoke Test | HTTP 200 check on CloudFront domain |
| Notify | Slack message on success/failure |

---

## Invalidation Strategy

Only `/index.html` is invalidated on each deploy (not `/*`).

This is intentional and cost-efficient:
- All JS, CSS, and asset files are content-hashed — their filenames change every build
- CloudFront naturally serves new files because the filenames are different
- Only `index.html` needs invalidation, since it references the new filenames
- First 1,000 invalidation paths/month are free; `/*` would consume that quota unnecessarily
