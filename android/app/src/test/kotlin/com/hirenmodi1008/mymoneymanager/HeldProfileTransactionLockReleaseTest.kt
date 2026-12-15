package com.hirenmodi1008.mymoneymanager

import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Test

class HeldProfileTransactionLockReleaseTest {
    @Test
    fun successfulReleaseClosesStreamBeforeRemovingOwnership() {
        val events = mutableListOf<String>()

        HeldProfileTransactionLockRelease.release(
            releaseLock = { events += "release" },
            closeStream = { events += "close" },
            removeOwnership = { events += "remove" }
        )

        assertEquals(listOf("release", "close", "remove"), events)
    }

    @Test
    fun releaseFailureRetainsStreamAndOwnershipWithoutCleanupRetry() {
        val failure = IllegalStateException("injected release failure")
        val events = mutableListOf<String>()

        try {
            HeldProfileTransactionLockRelease.release(
                releaseLock = {
                    events += "release"
                    throw failure
                },
                closeStream = { events += "close" },
                removeOwnership = { events += "remove" }
            )
        } catch (actual: IllegalStateException) {
            assertSame(failure, actual)
        }

        assertEquals(listOf("release"), events)
    }

    @Test
    fun closeFailureRetainsOwnershipAndDoesNotRetryClose() {
        val failure = IllegalStateException("injected close failure")
        val events = mutableListOf<String>()

        try {
            HeldProfileTransactionLockRelease.release(
                releaseLock = { events += "release" },
                closeStream = {
                    events += "close"
                    throw failure
                },
                removeOwnership = { events += "remove" }
            )
        } catch (actual: IllegalStateException) {
            assertSame(failure, actual)
        }

        assertEquals(listOf("release", "close"), events)
    }
}
