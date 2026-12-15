package com.hirenmodi1008.mymoneymanager

/**
 * Orders release of a held profile lock.
 *
 * Ownership is removed only after both the OS lock release and descriptor
 * stream close return successfully. If either operation throws, execution
 * stops immediately and the caller's ownership record is retained. The
 * coordinator deliberately does not retry a failed close or attempt cleanup
 * after an uncertain release.
 */
internal object HeldProfileTransactionLockRelease {
    fun release(
        releaseLock: () -> Unit,
        closeStream: () -> Unit,
        removeOwnership: () -> Unit
    ) {
        releaseLock()
        closeStream()
        removeOwnership()
    }
}
