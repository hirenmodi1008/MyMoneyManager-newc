package com.hirenmodi1008.mymoneymanager

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HeldProfileTransactionLockLifecycleTest {
    @Test
    fun failedUnlockRetainsLockAndDescriptorAndCanBeSafelyRetried() {
        val lifecycle = HeldProfileTransactionLockLifecycle(true)
        val events = mutableListOf<String>()
        lifecycle.cleanupFailedAcquisition(
            releaseLock = { events += "unlock"; throw IllegalStateException("unlock") },
            closeStream = { events += "close" }
        )
        assertTrue(lifecycle.lockHeld)
        assertFalse(lifecycle.closeAttempted)
        assertEquals(listOf("unlock"), events)

        lifecycle.release(
            releaseLock = { events += "unlock-retry" },
            closeStream = { events += "close" },
            removeOwnership = { events += "remove" }
        )
        assertTrue(lifecycle.descriptorClosed)
        assertEquals(listOf("unlock", "unlock-retry", "close", "remove"), events)
    }

    @Test
    fun failedCloseIsNeverRetriedAndOwnershipIsNotRemoved() {
        val lifecycle = HeldProfileTransactionLockLifecycle(false)
        val events = mutableListOf<String>()
        lifecycle.cleanupFailedAcquisition(
            releaseLock = { events += "unlock" },
            closeStream = { events += "close"; throw IllegalStateException("close") }
        )
        assertTrue(lifecycle.closeAttempted)
        assertFalse(lifecycle.descriptorClosed)

        try {
            lifecycle.release(
                releaseLock = { events += "unlock-retry" },
                closeStream = { events += "close-retry" },
                removeOwnership = { events += "remove" }
            )
        } catch (_: IllegalStateException) { }
        assertEquals(listOf("close"), events)
    }

    @Test
    fun successfulAcquisitionCleanupUnlocksThenCloses() {
        val lifecycle = HeldProfileTransactionLockLifecycle(true)
        val events = mutableListOf<String>()
        lifecycle.cleanupFailedAcquisition(
            releaseLock = { events += "unlock" },
            closeStream = { events += "close" }
        )
        assertFalse(lifecycle.lockHeld)
        assertTrue(lifecycle.descriptorClosed)
        assertEquals(listOf("unlock", "close"), events)
    }

    @Test
    fun closeFailureAfterSuccessfulUnlockDoesNotRepeatUnlockOrClose() {
        val lifecycle = HeldProfileTransactionLockLifecycle(true)
        val events = mutableListOf<String>()
        lifecycle.cleanupFailedAcquisition(
            releaseLock = { events += "unlock" },
            closeStream = { events += "close"; throw IllegalStateException("close") }
        )
        assertFalse(lifecycle.lockHeld)
        assertTrue(lifecycle.closeAttempted)
        lifecycle.cleanupFailedAcquisition(
            releaseLock = { events += "unlock-retry" },
            closeStream = { events += "close-retry" }
        )
        assertEquals(listOf("unlock", "close"), events)
    }
}
