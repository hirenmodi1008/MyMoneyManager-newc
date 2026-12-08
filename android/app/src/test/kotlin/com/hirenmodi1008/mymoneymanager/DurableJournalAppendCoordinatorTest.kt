package com.hirenmodi1008.mymoneymanager

import java.nio.charset.StandardCharsets
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class DurableJournalAppendCoordinatorTest {
    private class FakeOperations(initial: String) : DurableJournalAppendOperations {
        var current = initial.toByteArray(StandardCharsets.UTF_8)
        val appended = mutableListOf<ByteArray>()
        var readCount = 0

        override fun readCurrentJournal(): ByteArray {
            readCount += 1
            return current.copyOf()
        }

        override fun appendDurably(bytes: ByteArray) {
            appended += bytes.copyOf()
            current += bytes
        }
    }

    @Test
    fun appendsOnlyAfterExactPreviousSnapshotMatches() {
        val operations = FakeOperations("{\"sequence\":1}\n")
        val next = "{\"sequence\":2}\n".toByteArray()

        DurableJournalAppendCoordinator(operations).append(
            "{\"sequence\":1}",
            "{\"sequence\":2}\n"
        )

        assertEquals(1, operations.readCount)
        assertEquals(1, operations.appended.size)
        assertArrayEquals(next, operations.appended.single())
        assertEquals("{\"sequence\":1}\n{\"sequence\":2}\n",
            operations.current.toString(StandardCharsets.UTF_8))
    }

    @Test
    fun stalePreviousSnapshotIsRejectedWithoutAppend() {
        val operations = FakeOperations("{\"sequence\":3}\n")

        assertThrows(IllegalStateException::class.java) {
            DurableJournalAppendCoordinator(operations).append(
                "{\"sequence\":2}",
                "{\"sequence\":4}\n"
            )
        }

        assertEquals(0, operations.appended.size)
    }

    @Test
    fun incompleteExistingTailIsRejectedWithoutAppend() {
        val operations = FakeOperations("{\"sequence\":1}\npartial")

        assertThrows(IllegalStateException::class.java) {
            DurableJournalAppendCoordinator(operations).append(
                "{\"sequence\":1}",
                "{\"sequence\":2}\n"
            )
        }

        assertEquals(0, operations.appended.size)
    }

    @Test
    fun emptyJournalIsRejectedWithoutAppend() {
        val operations = FakeOperations("")

        assertThrows(IllegalStateException::class.java) {
            DurableJournalAppendCoordinator(operations).append(
                "{\"sequence\":1}",
                "{\"sequence\":2}\n"
            )
        }

        assertEquals(0, operations.appended.size)
    }

    @Test
    fun invalidNextSnapshotIsRejectedBeforeReadingOrAppending() {
        val operations = FakeOperations("{\"sequence\":1}\n")

        assertThrows(IllegalArgumentException::class.java) {
            DurableJournalAppendCoordinator(operations).append(
                "{\"sequence\":1}",
                "{\"sequence\":2}"
            )
        }

        assertEquals(0, operations.readCount)
        assertEquals(0, operations.appended.size)
    }

    @Test
    fun oversizedNextSnapshotIsRejectedBeforeReadingOrAppending() {
        val operations = FakeOperations("{\"sequence\":1}\n")
        val oversized = "x".repeat(16 * 1024) + "\n"

        assertThrows(IllegalArgumentException::class.java) {
            DurableJournalAppendCoordinator(operations).append(
                "{\"sequence\":1}",
                oversized
            )
        }

        assertEquals(0, operations.readCount)
        assertEquals(0, operations.appended.size)
    }
}
