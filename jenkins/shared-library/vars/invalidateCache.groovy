// jenkins/shared-library/vars/invalidateCache.groovy
// ============================================================
// Shared step: create a CloudFront cache invalidation and
// optionally wait for completion.
//
// Usage in Jenkinsfile:
//   invalidateCache(
//     distributionId: 'EXXXXXXXXX',
//     paths: ['/index.html'],       // default; use ['/*'] for full invalidation
//     waitForCompletion: true        // default true
//   )
// ============================================================

def call(Map config = [:]) {

    def distId  = config.distributionId ?: error('invalidateCache: distributionId is required')
    def paths   = config.paths          ?: ['/index.html']
    def wait    = config.containsKey('waitForCompletion') ? config.waitForCompletion : true
    def ref     = config.callerReference ?: "jenkins-${env.BUILD_NUMBER}-${System.currentTimeMillis()}"

    // Build the JSON paths argument inline
    def pathsJson = groovy.json.JsonOutput.toJson(paths)
    def quantity  = paths.size()

    echo "Creating CloudFront invalidation for distribution ${distId}"
    echo "Paths: ${pathsJson}"

    def invalidationId = sh(
        script: """
            aws cloudfront create-invalidation \
                --distribution-id ${distId} \
                --invalidation-batch '{
                    "Paths": {
                        "Quantity": ${quantity},
                        "Items": ${pathsJson}
                    },
                    "CallerReference": "${ref}"
                }' \
                --query 'Invalidation.Id' \
                --output text
        """,
        returnStdout: true
    ).trim()

    echo "Invalidation created: ${invalidationId}"
    env.CF_INVALIDATION_ID = invalidationId

    if (wait) {
        echo "Waiting for invalidation ${invalidationId} to complete..."
        sh """
            aws cloudfront wait invalidation-completed \
                --distribution-id ${distId} \
                --id ${invalidationId}
        """
        echo "Invalidation complete."
    }

    return invalidationId
}
