package com.hirenmodi1008.mymoneymanager

/**
 * Tracks ownership after a profile-lock acquisition or release encounters an
 * ambiguous OS error. A failed unlock may be retried; a failed close may not.
 */
internal class HeldProfileTransactionLockLifecycle(initialLockHeld: Boolean) {
    var lockHeld: Boolean = initialLockHeld
        private set
    var closeAttempted: Boolean = false
        private set
    var descriptorClosed: Boolean = false
        private set

    /**
     * Best-effort cleanup after acquisition failed. Never throws over the
     * original acquisition error. The caller must retain this lifecycle and
     * its stream whenever descriptorClosed is false.
     */
    fun cleanupFailedAcquisition(
        releaseLock: () -> Unit,
        closeStream: () -> Unit
    ) {
        if (lockHeld) {
            try {
                releaseLock()
                lockHeld = false
            } catch (_: Exception) {
                return
            }
        }
        attemptClose(closeStream)
    }

    /**
     * Release ownership in strict order. A failed unlock remains retryable.
     * A failed close is ambiguous and is deliberately never retried.
     */
    fun release(
        releaseLock: () -> Unit,
        closeStream: () -> Unit,
        removeOwnership: () -> Unit
    ) {
        if (lockHeld) {
            releaseLock()
            lockHeld = false
        }
        if (!descriptorClosed) {
            if (closeAttempted) {
                throw IllegalStateException(
                    "Profile transaction lock close previously failed; manual review required"
                )
            }
            attemptClose(closeStream)
        }
        check(descriptorClosed) { "Profile transaction lock descriptor is not confirmed closed" }
        removeOwnership()
    }

    private fun attemptClose(closeStream: () -> Unit) {
        if (closeAttempted) return
        closeAttempted = true
        try {
            closeStream()
            descriptorClosed = true
        } catch (_: Exception) {
            // Do not retry close: the descriptor's state is ambiguous.
        }
    }
}
