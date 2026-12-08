package com.hirenmodi1008.mymoneymanager

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class DurableJournalWriteCoordinatorTest {
    private class FakeOperations(
        private val writeResults: MutableList<Any>,
        private val failSyncFile: Boolean = false,
        private val failSyncDirectory: Boolean = false
    ) : DurableJournalWriteOperations {
        val persisted = mutableListOf<Byte>()
        val calls = mutableListOf<String>()

        override fun write(bytes: ByteArray, offset: Int, length: Int): Int {
            calls += "write:$offset:$length"
            val result = if (writeResults.isEmpty()) length else writeResults.removeAt(0)
            if (result is JournalWriteInterruptedException) throw result
            if (result is RuntimeException) throw result
            val count = result as Int
            if (count > 0 && count <= length) {
                for (i in offset until offset + count) persisted += bytes[i]
            }
            return count
        }

        override fun syncFile() {
            calls += "sync-file"
            if (failSyncFile) throw IllegalStateException("Injected file sync failure")
        }

        override fun syncParentDirectory() {
            calls += "sync-directory"
            if (failSyncDirectory) throw IllegalStateException("Injected directory sync failure")
        }
    }

    @Test
    fun retriesInterruptedWriteAndCompletesShortWritesBeforeSyncing() {
        val operations = FakeOperations(
            mutableListOf(
                JournalWriteInterruptedException(),
                2,
                1
            )
        )
        val payload = "abc".toByteArray()

        DurableJournalWriteCoordinator(operations).append(payload)

        assertArrayEquals(payload, operations.persisted.toByteArray())
        assertEquals(
            listOf(
                "write:0:3",
                "write:0:3",
                "write:2:1",
                "sync-file",
                "sync-directory"
            ),
            operations.calls
        )
    }

    @Test
    fun zeroByteWriteFailsAndDoesNotSyncOrTruncatePartialTail() {
        val operations = FakeOperations(mutableListOf(2, 0))

        assertThrows(IllegalStateException::class.java) {
            DurableJournalWriteCoordinator(operations).append("abcd".toByteArray())
        }

        assertEquals("ab", operations.persisted.toByteArray().decodeToString())
        assertEquals(listOf("write:0:4", "write:2:2"), operations.calls)
    }

    @Test
    fun oversizedWriteResultFailsClosed() {
        val operations = FakeOperations(mutableListOf(5))

        assertThrows(IllegalStateException::class.java) {
            DurableJournalWriteCoordinator(operations).append("abcd".toByteArray())
        }

        assertEquals(emptyList<Byte>(), operations.persisted)
        assertEquals(listOf("write:0:4"), operations.calls)
    }

    @Test
    fun fileSyncFailurePreventsDirectorySyncAndPreservesWrittenBytes() {
        val operations = FakeOperations(mutableListOf(), failSyncFile = true)

        assertThrows(IllegalStateException::class.java) {
            DurableJournalWriteCoordinator(operations).append("record\n".toByteArray())
        }

        assertEquals("record\n", operations.persisted.toByteArray().decodeToString())
        assertEquals(listOf("write:0:7", "sync-file"), operations.calls)
    }

    @Test
    fun directorySyncFailureIsReportedAfterFileSync() {
        val operations = FakeOperations(mutableListOf(), failSyncDirectory = true)

        assertThrows(IllegalStateException::class.java) {
            DurableJournalWriteCoordinator(operations).append("record\n".toByteArray())
        }

        assertEquals(
            listOf("write:0:7", "sync-file", "sync-directory"),
            operations.calls
        )
    }
    @Test
    fun negativeWriteResultFailsClosedWithoutSync() {
        val operations = FakeOperations(mutableListOf(-1))

        assertThrows(IllegalStateException::class.java) {
            DurableJournalWriteCoordinator(operations).append("abcd".toByteArray())
        }

        assertEquals(emptyList<Byte>(), operations.persisted)
        assertEquals(listOf("write:0:4"), operations.calls)
    }

    @Test
    fun emptyAppendIsRejectedBeforeAnyNativeOperation() {
        val operations = FakeOperations(mutableListOf())

        assertThrows(IllegalArgumentException::class.java) {
            DurableJournalWriteCoordinator(operations).append(byteArrayOf())
        }

        assertEquals(emptyList<Byte>(), operations.persisted)
        assertEquals(emptyList<String>(), operations.calls)
    }

    @Test
    fun writeExceptionAfterPartialProgressPreservesPrefixAndSkipsSync() {
        val operations = FakeOperations(
            mutableListOf(2, IllegalStateException("Injected write failure"))
        )

        assertThrows(IllegalStateException::class.java) {
            DurableJournalWriteCoordinator(operations).append("abcd".toByteArray())
        }

        assertEquals("ab", operations.persisted.toByteArray().decodeToString())
        assertEquals(listOf("write:0:4", "write:2:2"), operations.calls)
    }

}
