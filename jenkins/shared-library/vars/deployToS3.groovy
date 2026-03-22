// jenkins/shared-library/vars/deployToS3.groovy
// ============================================================
// Shared step: sync SPA build directory to S3
//
// Usage in Jenkinsfile:
//   deployToS3(
//     bucket: 'my-app-production',
//     buildDir: 'build',
//     region: 'us-east-1'
//   )
// ============================================================

def call(Map config = [:]) {

    def bucket   = config.bucket   ?: error('deployToS3: bucket is required')
    def buildDir = config.buildDir ?: 'build'
    def region   = config.region   ?: 'us-east-1'
    def prefix   = config.prefix   ?: ''           // optional S3 key prefix

    def s3Target = prefix ? "s3://${bucket}/${prefix}/" : "s3://${bucket}/"

    echo "Deploying ${buildDir}/ to ${s3Target} (region: ${region})"

    // 1. Hashed assets — long cache, immutable
    sh """
        aws s3 sync ${buildDir}/ ${s3Target} \
            --region ${region} \
            --exclude 'index.html' \
            --exclude '*.map' \
            --cache-control 'public, max-age=31536000, immutable' \
            --delete \
            --no-progress
    """

    // 2. index.html — always re-fetch
    sh """
        aws s3 cp ${buildDir}/index.html ${s3Target}index.html \
            --region ${region} \
            --cache-control 'no-cache, no-store, must-revalidate' \
            --content-type 'text/html; charset=utf-8'
    """

    echo "S3 sync complete -> ${s3Target}"
}
