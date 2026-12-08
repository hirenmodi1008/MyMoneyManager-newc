package com.hirenmodi1008.mymoneymanager

/**
 * Operations required to durably append a byte sequence.
 * write() may complete partially or signal an interrupted system call.
 */
internal interface DurableJournalWriteOperations {
    @Throws(JournalWriteInterruptedException::class)
    fun write(bytes: ByteArray, offset: Int, length: Int): Int
    fun syncFile()
    fun syncParentDirectory()
}

internal class JournalWriteInterruptedException(cause: Throwable? = null) :
    Exception("Journal write interrupted", cause)

/**
 * Shared production/test write loop. It never truncates or compensates a
 * partially written journal. The caller owns locking and file identity checks.
 */
internal class DurableJournalWriteCoordinator(
    private val operations: DurableJournalWriteOperations
) {
    fun append(bytes: ByteArray) {
        require(bytes.isNotEmpty()) { "Journal append must not be empty" }
        var offset = 0
        while (offset < bytes.size) {
            val written = try {
                operations.write(bytes, offset, bytes.size - offset)
            } catch (_: JournalWriteInterruptedException) {
                continue
            }
            check(written > 0) { "Journal write returned no progress" }
            check(written <= bytes.size - offset) { "Journal write exceeded requested length" }
            offset += written
        }
        operations.syncFile()
        operations.syncParentDirectory()
    }
}
