package com.hirenmodi1008.mymoneymanager

import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class DurableJournalProcessLockTest {
    @Test
    fun concurrentCallersAreSerializedWithinOneProcess() {
        val ready = CountDownLatch(2)
        val start = CountDownLatch(1)
        val finished = CountDownLatch(2)
        val active = AtomicInteger(0)
        val maximumActive = AtomicInteger(0)
        val failure = AtomicReference<Throwable?>(null)

        repeat(2) {
            Thread {
                try {
                    ready.countDown()
                    assertTrue(start.await(5, TimeUnit.SECONDS))
                    DurableJournalProcessLock.withLock {
                        val current = active.incrementAndGet()
                        maximumActive.updateAndGet { previous -> maxOf(previous, current) }
                        try {
                            Thread.sleep(100)
                        } finally {
                            active.decrementAndGet()
                        }
                    }
                } catch (error: Throwable) {
                    failure.compareAndSet(null, error)
                } finally {
                    finished.countDown()
                }
            }.start()
        }

        assertTrue("Workers did not become ready", ready.await(5, TimeUnit.SECONDS))
        start.countDown()
        assertTrue("Workers did not finish", finished.await(5, TimeUnit.SECONDS))
        failure.get()?.let { throw AssertionError("Concurrent worker failed", it) }
        assertEquals(1, maximumActive.get())
        assertEquals(0, active.get())
    }

    @Test
    fun lockIsReleasedWhenActionThrows() {
        try {
            DurableJournalProcessLock.withLock {
                throw IllegalStateException("injected failure")
            }
            fail("Expected injected failure")
        } catch (expected: IllegalStateException) {
            assertEquals("injected failure", expected.message)
        }

        assertEquals("ok", DurableJournalProcessLock.withLock { "ok" })
    }
}
