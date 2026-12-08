package com.hirenmodi1008.mymoneymanager

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.charset.StandardCharsets
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Exercises the real append-validation and durable-write coordinators together.
 * The in-memory adapter models the exact production composition while allowing
 * deterministic short writes and sync failures without Android framework APIs.
 */
class DurableJournalAppendIntegrationTest {
    private class JournalAdapter(
        initialJournal: String,
        private val maxWriteSize: Int = Int.MAX_VALUE,
        private val failOnWriteCall: Int? = null,
        private val failFileSync: Boolean = false,
        private val failDirectorySync: Boolean = false
    ) : DurableJournalAppendOperations {
        private val journal = ByteArrayOutputStream().apply {
            write(initialJournal.toByteArray(StandardCharsets.UTF_8))
        }
        private var writeCalls = 0
        var fileSyncCount = 0
            private set
        var directorySyncCount = 0
            private set

        fun journalText(): String = journal.toByteArray().toString(StandardCharsets.UTF_8)

        override fun readCurrentJournal(): ByteArray = journal.toByteArray()

        override fun appendDurably(bytes: ByteArray) {
            DurableJournalWriteCoordinator(object : DurableJournalWriteOperations {
                override fun write(bytes: ByteArray, offset: Int, length: Int): Int {
                    writeCalls += 1
                    if (writeCalls == failOnWriteCall) {
                        throw IOException("Injected write failure")
                    }
                    val count = minOf(length, maxWriteSize)
                    journal.write(bytes, offset, count)
                    return count
                }

                override fun syncFile() {
                    fileSyncCount += 1
                    if (failFileSync) throw IOException("Injected file sync failure")
                }

                override fun syncParentDirectory() {
                    directorySyncCount += 1
                    if (failDirectorySync) {
                        throw IOException("Injected directory sync failure")
                    }
                }
            }).append(bytes)
        }
    }

    private val previous = "{\"sequence\":1}"
    private val next = "{\"sequence\":2}\n"

    @Test
    fun shortWritesAreCompletedBeforeFileAndDirectorySync() {
        val adapter = JournalAdapter("$previous\n", maxWriteSize = 3)

        DurableJournalAppendCoordinator(adapter).append(previous, next)

        assertEquals("$previous\n$next", adapter.journalText())
        assertTrue(adapter.fileSyncCount == 1)
        assertTrue(adapter.directorySyncCount == 1)
    }

    @Test
    fun partialWriteFailurePreservesTailAndSkipsBothSyncs() {
        val adapter = JournalAdapter("$previous\n", maxWriteSize = 4, failOnWriteCall = 2)

        assertThrows(IOException::class.java) {
            DurableJournalAppendCoordinator(adapter).append(previous, next)
        }

        assertEquals("$previous\n" + next.substring(0, 4), adapter.journalText())
        assertEquals(0, adapter.fileSyncCount)
        assertEquals(0, adapter.directorySyncCount)
        assertFalse(adapter.journalText().endsWith("\n"))
    }

    @Test
    fun fileSyncFailurePreservesCompleteAppendAndSkipsDirectorySync() {
        val adapter = JournalAdapter("$previous\n", failFileSync = true)

        assertThrows(IOException::class.java) {
            DurableJournalAppendCoordinator(adapter).append(previous, next)
        }

        assertEquals("$previous\n$next", adapter.journalText())
        assertEquals(1, adapter.fileSyncCount)
        assertEquals(0, adapter.directorySyncCount)
    }

    @Test
    fun directorySyncFailurePreservesCompleteAppendAndReportsFailure() {
        val adapter = JournalAdapter("$previous\n", failDirectorySync = true)

        assertThrows(IOException::class.java) {
            DurableJournalAppendCoordinator(adapter).append(previous, next)
        }

        assertEquals("$previous\n$next", adapter.journalText())
        assertEquals(1, adapter.fileSyncCount)
        assertEquals(1, adapter.directorySyncCount)
    }
}
