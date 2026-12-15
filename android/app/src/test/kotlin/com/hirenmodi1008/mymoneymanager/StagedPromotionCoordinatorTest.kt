package com.hirenmodi1008.mymoneymanager

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertThrows
import org.junit.Test

class StagedPromotionCoordinatorTest {
    private val source = "/private/staging/item.stage"
    private val destination = "/private/staging/item.ready"
    private val directory = "/private/staging"
    private val identity = PromotionFileIdentity(device = 7L, inode = 41L)

    private class FakeOperations(
        initialSource: PromotionFileIdentity,
        private val failOnDirectorySync: Int? = null,
        private val failBeforeUnlink: Boolean = false,
        private val openedIdentity: PromotionFileIdentity? = null,
        private val destinationInspectionIdentity: PromotionFileIdentity? = null,
        private val sourceIdentityOnSecondInspection: PromotionFileIdentity? = null
    ) : PromotionFileOperations {
        val entries = linkedMapOf(sourcePath to initialSource)
        val calls = mutableListOf<String>()
        private var directorySyncCount = 0
        private var sourceInspectionCount = 0

        override fun inspectRegularFile(path: String): PromotionFileIdentity {
            calls += "inspect:$path"
            if (path == sourcePath) {
                sourceInspectionCount += 1
                if (sourceInspectionCount == 2 && sourceIdentityOnSecondInspection != null) {
                    return sourceIdentityOnSecondInspection
                }
            }
            if (path == destinationPath && destinationInspectionIdentity != null) {
                return destinationInspectionIdentity
            }
            return entries[path] ?: throw IllegalStateException("Missing entry: $path")
        }

        override fun openAndSyncRegularFile(path: String): PromotionFileIdentity {
            calls += "open-sync:$path"
            return openedIdentity ?: (entries[path]
                ?: throw IllegalStateException("Missing entry: $path"))
        }

        override fun createExclusiveLink(sourcePath: String, destinationPath: String) {
            calls += "link:$destinationPath"
            check(!entries.containsKey(destinationPath)) { "Destination already exists" }
            entries[destinationPath] = entries[sourcePath]
                ?: throw IllegalStateException("Missing source")
        }

        override fun syncDirectory(directoryPath: String) {
            calls += "sync:$directoryPath"
            directorySyncCount += 1
            if (directorySyncCount == failOnDirectorySync) {
                throw IllegalStateException("Injected directory sync failure")
            }
        }

        override fun unlinkIfIdentityMatches(
            path: String,
            expected: PromotionFileIdentity
        ) {
            calls += "unlink:$path"
            check(entries[path] == expected) { "Source identity changed" }
            if (failBeforeUnlink) throw IllegalStateException("Injected unlink failure")
            entries.remove(path)
        }

        companion object {
            const val sourcePath = "/private/staging/item.stage"
            const val destinationPath = "/private/staging/item.ready"
        }
    }

    @Test
    fun successfulPromotionUsesLinkSyncUnlinkSyncOrder() {
        val operations = FakeOperations(identity)

        StagedPromotionCoordinator(operations).promote(source, destination, directory)

        assertFalse(operations.entries.containsKey(source))
        assertEquals(identity, operations.entries[destination])
        assertEquals(
            listOf(
                "inspect:$source",
                "open-sync:$source",
                "link:$destination",
                "inspect:$destination",
                "sync:$directory",
                "inspect:$source",
                "unlink:$source",
                "sync:$directory"
            ),
            operations.calls
        )
    }

    @Test
    fun firstDirectorySyncFailureLeavesBothNamesForSameFile() {
        val operations = FakeOperations(identity, failOnDirectorySync = 1)

        assertThrows(IllegalStateException::class.java) {
            StagedPromotionCoordinator(operations).promote(source, destination, directory)
        }

        assertEquals(identity, operations.entries[source])
        assertEquals(identity, operations.entries[destination])
        assertTrue(operations.calls.none { it == "unlink:$source" })
    }

    @Test
    fun finalDirectorySyncFailureLeavesDestinationAndDoesNotRestoreSource() {
        val operations = FakeOperations(identity, failOnDirectorySync = 2)

        assertThrows(IllegalStateException::class.java) {
            StagedPromotionCoordinator(operations).promote(source, destination, directory)
        }

        assertFalse(operations.entries.containsKey(source))
        assertEquals(identity, operations.entries[destination])
        assertEquals(
            listOf(
                "inspect:$source",
                "open-sync:$source",
                "link:$destination",
                "inspect:$destination",
                "sync:$directory",
                "inspect:$source",
                "unlink:$source",
                "sync:$directory"
            ),
            operations.calls
        )
    }

    @Test
    fun openedDescriptorIdentityMismatchStopsBeforeLink() {
        val differentIdentity = PromotionFileIdentity(device = 7L, inode = 99L)
        val operations = FakeOperations(identity, openedIdentity = differentIdentity)

        assertThrows(IllegalStateException::class.java) {
            StagedPromotionCoordinator(operations).promote(source, destination, directory)
        }

        assertEquals(identity, operations.entries[source])
        assertFalse(operations.entries.containsKey(destination))
        assertTrue(operations.calls.none { it.startsWith("link:") })
    }

    @Test
    fun existingDestinationIsNeverOverwritten() {
        val operations = FakeOperations(identity)
        operations.entries[destination] = PromotionFileIdentity(device = 7L, inode = 88L)

        assertThrows(IllegalStateException::class.java) {
            StagedPromotionCoordinator(operations).promote(source, destination, directory)
        }

        assertEquals(identity, operations.entries[source])
        assertEquals(PromotionFileIdentity(device = 7L, inode = 88L), operations.entries[destination])
    }

    @Test
    fun unlinkFailureLeavesBothNamesAndDoesNotAttemptRollback() {
        val operations = FakeOperations(identity, failBeforeUnlink = true)

        assertThrows(IllegalStateException::class.java) {
            StagedPromotionCoordinator(operations).promote(source, destination, directory)
        }

        assertEquals(identity, operations.entries[source])
        assertEquals(identity, operations.entries[destination])
        assertEquals(1, operations.calls.count { it.startsWith("sync:") })
    }
    @Test
    fun destinationIdentityMismatchStopsBeforeDirectorySyncAndUnlink() {
        val unexpected = PromotionFileIdentity(device = 7L, inode = 123L)
        val operations = FakeOperations(identity, destinationInspectionIdentity = unexpected)

        assertThrows(IllegalStateException::class.java) {
            StagedPromotionCoordinator(operations).promote(source, destination, directory)
        }

        assertEquals(identity, operations.entries[source])
        assertEquals(identity, operations.entries[destination])
        assertTrue(operations.calls.none { it.startsWith("sync:") })
        assertTrue(operations.calls.none { it.startsWith("unlink:") })
    }

    @Test
    fun sourceIdentityChangeBeforeUnlinkStopsWithoutRemovingEitherName() {
        val replacement = PromotionFileIdentity(device = 7L, inode = 222L)
        val operations = FakeOperations(identity, sourceIdentityOnSecondInspection = replacement)

        assertThrows(IllegalStateException::class.java) {
            StagedPromotionCoordinator(operations).promote(source, destination, directory)
        }

        assertEquals(identity, operations.entries[source])
        assertEquals(identity, operations.entries[destination])
        assertEquals(1, operations.calls.count { it.startsWith("sync:") })
        assertTrue(operations.calls.none { it.startsWith("unlink:") })
    }

}
