package com.hirenmodi1008.mymoneymanager

import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock

/**
 * Serializes journal operations inside this process before the OS file lock
 * is acquired. FileChannel.lock() alone can throw
 * OverlappingFileLockException when another thread in this JVM holds an
 * overlapping lock through a different channel.
 */
internal object DurableJournalProcessLock {
    private val lock = ReentrantLock(true)

    fun <T> withLock(action: () -> T): T = lock.withLock(action)
}
