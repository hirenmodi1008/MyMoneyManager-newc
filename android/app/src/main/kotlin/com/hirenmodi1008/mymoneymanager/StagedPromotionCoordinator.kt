package com.hirenmodi1008.mymoneymanager

/**
 * Stable filesystem identity captured from a no-follow stat operation.
 * Device and inode are compared before any destructive source operation.
 */
internal data class PromotionFileIdentity(
    val device: Long,
    val inode: Long
)

/**
 * Filesystem boundary used by the production promotion coordinator.
 *
 * Android's implementation performs the real Os/FileDescriptor operations.
 * JVM tests inject a deterministic in-memory implementation.
 */
internal interface PromotionFileOperations {
    fun inspectRegularFile(path: String): PromotionFileIdentity
    fun openAndSyncRegularFile(path: String): PromotionFileIdentity
    fun createExclusiveLink(sourcePath: String, destinationPath: String)
    fun syncDirectory(directoryPath: String)
    fun unlinkIfIdentityMatches(path: String, expected: PromotionFileIdentity)
}

/**
 * The production promotion sequence shared by the Android adapter and tests.
 *
 * Android uses link+unlink, not rename. Failures are intentionally propagated
 * without attempting a compensating rollback.
 */
internal class StagedPromotionCoordinator(
    private val operations: PromotionFileOperations
) {
    fun promote(sourcePath: String, destinationPath: String, directoryPath: String) {
        val inspectedSource = operations.inspectRegularFile(sourcePath)
        val openedSource = operations.openAndSyncRegularFile(sourcePath)
        check(openedSource == inspectedSource) {
            "Opened staged source changed identity"
        }

        operations.createExclusiveLink(sourcePath, destinationPath)

        val promotedDestination = operations.inspectRegularFile(destinationPath)
        check(promotedDestination == openedSource) {
            "Promoted destination does not match staged source"
        }

        operations.syncDirectory(directoryPath)

        val currentSource = operations.inspectRegularFile(sourcePath)
        check(currentSource == openedSource) {
            "Staged source changed before unlink"
        }

        operations.unlinkIfIdentityMatches(sourcePath, openedSource)
        operations.syncDirectory(directoryPath)
    }
}
