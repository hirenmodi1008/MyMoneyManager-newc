package com.hirenmodi1008.mymoneymanager

import java.nio.charset.StandardCharsets

/**
 * Validates the journal's last complete snapshot before appending a new one.
 * The caller must hold the cross-process journal lock for the entire call.
 * The operations adapter remains responsible for no-follow descriptor identity
 * checks and durable file + parent-directory synchronization.
 */
internal interface DurableJournalAppendOperations {
    fun readCurrentJournal(): ByteArray
    fun appendDurably(bytes: ByteArray)
}

internal class DurableJournalAppendCoordinator(
    private val operations: DurableJournalAppendOperations
) {
    fun append(expectedPreviousSnapshot: String, nextSnapshot: String) {
        require(expectedPreviousSnapshot.isNotEmpty()) {
            "Expected previous journal snapshot must not be empty"
        }
        require(nextSnapshot.isNotEmpty() && nextSnapshot.endsWith("\n")) {
            "Next journal snapshot must be non-empty and newline-terminated"
        }

        val nextBytes = nextSnapshot.toByteArray(StandardCharsets.UTF_8)
        require(nextBytes.size <= MAX_SNAPSHOT_BYTES) {
            "Next journal snapshot exceeds 16 KiB"
        }

        val currentBytes = operations.readCurrentJournal()
        check(currentBytes.isNotEmpty() && currentBytes.size <= MAX_JOURNAL_BYTES) {
            "Current journal is empty or exceeds 1 MiB"
        }
        check(currentBytes.last() == NEWLINE_BYTE) {
            "Current journal ends with an incomplete snapshot"
        }

        val currentText = String(currentBytes, StandardCharsets.UTF_8)
        val lastSnapshot = currentText.substringBeforeLast("\n")
            .substringAfterLast("\n")
        check(lastSnapshot == expectedPreviousSnapshot) {
            "Transaction journal changed before append"
        }

        operations.appendDurably(nextBytes)
    }

    private companion object {
        const val MAX_SNAPSHOT_BYTES = 16 * 1024
        const val MAX_JOURNAL_BYTES = 1024 * 1024
        const val NEWLINE_BYTE: Byte = 0x0A
    }
}
