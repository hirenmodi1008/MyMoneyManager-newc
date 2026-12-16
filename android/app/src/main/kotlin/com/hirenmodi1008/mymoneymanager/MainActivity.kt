package com.hirenmodi1008.mymoneymanager

import android.content.Intent
import android.os.Build
import android.os.ParcelFileDescriptor
import android.system.Os
import android.system.OsConstants
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.io.ByteArrayOutputStream
import java.nio.charset.StandardCharsets
import java.util.concurrent.ConcurrentHashMap
import org.json.JSONObject

private const val O_DIRECTORY_FLAG = 0x10000

class MainActivity : FlutterActivity() {
    private val channelName = "com.hirenmodi1008/money_manager/restore_fs"
    private val quickEntryChannelName = "com.hirenmodi1008/money_manager/quick_entry"
    private var quickEntryChannel: MethodChannel? = null

    private fun quickEntryRouteFromIntent(): String? {
        if (intent?.action != QuickEntryAppWidgetProvider.ACTION_QUICK_ENTRY) return null
        val kind = intent?.getStringExtra(QuickEntryAppWidgetProvider.EXTRA_QUICK_ENTRY_KIND)
        if (kind !in setOf("income", "expense", "transfer")) return null
        return "/transaction/new/$kind"
    }

    private fun consumeQuickEntryRoute(): String? {
        val route = quickEntryRouteFromIntent()
        if (route != null) {
            intent?.action = null
            intent?.removeExtra(QuickEntryAppWidgetProvider.EXTRA_QUICK_ENTRY_KIND)
        }
        return route
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = quickEntryRouteFromIntent() ?: return
        quickEntryChannel?.invokeMethod("openQuickEntry", route)
    }

    private external fun nativeInspectStagingPath(
        trustedStagingRootPath: String,
        generatedPathComponents: Array<String>
    ): LongArray

    private external fun nativeVerifyHeldProfileLockDescriptor(
        heldLockFd: Int,
        trustedNoBackupRootPath: String,
        profileId: String
    ): LongArray

    private external fun nativeRunReceiptsDirectoryTransaction(
        heldLockFd: Int,
        trustedFilesRootPath: String,
        trustedNoBackupRootPath: String,
        profileId: String,
        transactionId: String,
        journalFileName: String,
        originalName: String,
        selectedName: String,
        intentPrevious: String,
        intentNext: String,
        completePrevious: String,
        completeNext: String,
        manualBeforePrevious: String,
        manualBeforeNext: String,
        manualAfterPrevious: String,
        manualAfterNext: String
    ): LongArray

    private external fun nativeRenameReceiptsDirectoryNoReplace(
        heldLockFd: Int,
        trustedFilesRootPath: String,
        trustedNoBackupRootPath: String,
        profileId: String,
        originalName: String,
        selectedName: String,
        sourceParentKind: Int,
        sourceName: String,
        destinationParentKind: Int,
        destinationName: String,
        expectedCanonicalDevice: Long,
        expectedCanonicalInode: Long,
        expectedStagingDevice: Long,
        expectedStagingInode: Long,
        expectedSourceDevice: Long,
        expectedSourceInode: Long
    ): LongArray

    /**
     * Private read-only C/O/S entry probe. It is intentionally not exposed
     * through Flutter MethodChannel. The native side derives only fixed
     * Context child roots and validates every generated leaf name.
     *
     * Result slots:
     * 0 status, 1 errno, 2-6 parent identities/filesystem,
     * 7-10 canonical entry, 11-14 original entry, 15-18 selected entry,
     * 19 parent identity revalidation, 20 entry inspection, 21 full-tree-safe.
     */
    private external fun nativeInspectReceiptsDirectoryEntries(
        trustedFilesRootPath: String,
        trustedNoBackupRootPath: String,
        profileId: String,
        originalName: String,
        selectedName: String
    ): LongArray

    @Suppress("unused")
    private fun inspectReceiptsDirectoryEntriesDescriptorRelative(
        profileId: String,
        originalName: String,
        selectedName: String
    ): LongArray {
        validateProfileTransactionIdentifiers(profileId, "m210_read_only_probe")
        if (!Regex("^[A-Za-z0-9_-]{1,120}$").matches(originalName) ||
            !Regex("^[A-Za-z0-9_-]{1,120}$").matches(selectedName) ||
            originalName == profileId || originalName == selectedName ||
            selectedName == profileId) {
            throw IllegalArgumentException("Invalid generated receipts entry names")
        }
        System.loadLibrary("money_manager_restore_fs")
        return nativeInspectReceiptsDirectoryEntries(
            filesDir.canonicalPath,
            noBackupFilesDir.canonicalPath,
            profileId,
            originalName,
            selectedName
        )
    }

    /**
     * Private native probe. It is deliberately not registered on MethodChannel
     * until the JNI build and device tests have been completed.
     */
    @Suppress("unused")
    private fun inspectStagingPathDescriptorRelative(
        generatedPathComponents: Array<String>
    ): LongArray {
        if (generatedPathComponents.isEmpty() || generatedPathComponents.size > 32 ||
            generatedPathComponents.any {
                !Regex("^[A-Za-z0-9_-]{1,120}$").matches(it)
            }) {
            throw IllegalArgumentException("Invalid generated staging path components")
        }
        System.loadLibrary("money_manager_restore_fs")
        return nativeInspectStagingPath(stagingDirectory().path, generatedPathComponents)
    }


    private external fun nativeCompareDocumentsDirectoryIdentity(
        trustedContextDirectoryPath: String,
        documentsCandidatePath: String
    ): LongArray

    /**
     * Private, read-only parity probe. The candidate is the path returned by
     * Dart's getApplicationDocumentsDirectory(). It is accepted only when its
     * canonical path matches this Activity's Context-derived filesDir and its
     * final entry is a real directory. This is intentionally not MethodChannel
     * registered until Android runtime tests are available.
     */
    @Suppress("unused")
    private fun inspectDocumentsDirectoryParity(
        documentsCandidatePath: String
    ): LongArray {
        if (documentsCandidatePath.isBlank() ||
            !File(documentsCandidatePath).isAbsolute) {
            throw IllegalArgumentException("Documents candidate must be an absolute path")
        }
        val trustedDocumentsDirectory = filesDir.canonicalFile
        val candidate = File(documentsCandidatePath)
        if (candidate.canonicalFile != trustedDocumentsDirectory) {
            throw IllegalArgumentException(
                "Path-provider documents directory does not match Context filesDir"
            )
        }
        val candidateStat = Os.lstat(candidate.path)
        if ((candidateStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFDIR) {
            throw IllegalStateException("Documents candidate is not a real directory")
        }
        try {
            System.loadLibrary("money_manager_restore_fs")
            return nativeCompareDocumentsDirectoryIdentity(
                trustedDocumentsDirectory.path,
                candidate.path
            )
        } catch (error: LinkageError) {
            throw IllegalStateException("Native documents parity probe is unavailable", error)
        }
    }

    private data class HeldProfileTransactionLock(
        val profileId: String,
        val stream: FileOutputStream?,
        val lock: java.nio.channels.FileLock?,
        val closeDescriptor: () -> Unit,
        val lifecycle: HeldProfileTransactionLockLifecycle
    )

    private val heldProfileTransactionLocks =
        ConcurrentHashMap<String, HeldProfileTransactionLock>()

    private fun validateProfileTransactionIdentifiers(profileId: String, transactionId: String) {
        if (!Regex("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
                .matches(profileId)) {
            throw IllegalArgumentException("Invalid canonical profile identifier")
        }
        if (!Regex("^[A-Za-z0-9_-]{1,120}$").matches(transactionId)) {
            throw IllegalArgumentException("Invalid generated transaction identifier")
        }
    }

    @Synchronized
    private fun acquireProfileTransactionLock(profileId: String, transactionId: String): Boolean {
        validateProfileTransactionIdentifiers(profileId, transactionId)
        if (heldProfileTransactionLocks.containsKey(transactionId)) {
            throw IllegalStateException("Transaction lock is already held in this process")
        }
        val directory = stagingDirectory()
        val lockFile = safeChild(directory, "profile_" + profileId, ".transaction.lock")
        val lockFd = Os.open(
            lockFile.path,
            OsConstants.O_CREAT or OsConstants.O_RDWR or OsConstants.O_NOFOLLOW,
            0x180
        )
        val lifecycle = HeldProfileTransactionLockLifecycle(false)
        val stream = try {
            FileOutputStream(lockFd)
        } catch (error: Exception) {
            lifecycle.cleanupFailedAcquisition(
                releaseLock = {},
                closeStream = { Os.close(lockFd) }
            )
            if (!lifecycle.descriptorClosed) {
                val retained = HeldProfileTransactionLock(
                    profileId = profileId,
                    stream = null,
                    lock = null,
                    closeDescriptor = { Os.close(lockFd) },
                    lifecycle = lifecycle
                )
                check(heldProfileTransactionLocks.putIfAbsent(transactionId, retained) == null) {
                    "Unable to retain ownership of an ambiguously open profile lock descriptor"
                }
            }
            throw error
        }
        var acquiredLock: java.nio.channels.FileLock? = null
        try {
            val lockStat = Os.fstat(stream.fd)
            if ((lockStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG) {
                throw IllegalStateException("Profile transaction lock is not a regular file")
            }
            val pathStat = Os.lstat(lockFile.path)
            if ((pathStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                pathStat.st_dev != lockStat.st_dev || pathStat.st_ino != lockStat.st_ino) {
                throw IllegalStateException("Profile transaction lock path changed identity")
            }

            val lock = stream.channel.tryLock()
                ?: throw IllegalStateException("Profile transaction lock is held by another process")
            acquiredLock = lock
            val heldLifecycle = HeldProfileTransactionLockLifecycle(true)
            val lockedPathStat = Os.lstat(lockFile.path)
            if ((lockedPathStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                lockedPathStat.st_dev != lockStat.st_dev ||
                lockedPathStat.st_ino != lockStat.st_ino) {
                throw IllegalStateException("Profile transaction lock path changed while acquiring lock")
            }
            syncDirectory(directory)
            val held = HeldProfileTransactionLock(
                profileId, stream, lock, { stream.close() }, heldLifecycle
            )
            if (heldProfileTransactionLocks.putIfAbsent(transactionId, held) != null) {
                throw IllegalStateException("Transaction identifier is already locked")
            }
            return true
        } catch (error: Exception) {
            val cleanupLifecycle = if (acquiredLock == null) lifecycle
                else HeldProfileTransactionLockLifecycle(true)
            cleanupLifecycle.cleanupFailedAcquisition(
                releaseLock = { acquiredLock?.release() },
                closeStream = { stream.close() }
            )
            if (!cleanupLifecycle.descriptorClosed) {
                val retained = HeldProfileTransactionLock(
                    profileId, stream, acquiredLock, { stream.close() }, cleanupLifecycle
                )
                heldProfileTransactionLocks.putIfAbsent(transactionId, retained)
            }
            throw error
        }
    }

    @Synchronized
    private fun releaseProfileTransactionLock(profileId: String, transactionId: String): Boolean {
        validateProfileTransactionIdentifiers(profileId, transactionId)
        val held = heldProfileTransactionLocks[transactionId]
            ?: throw IllegalStateException("Transaction lock is not held by this process")
        if (held.profileId != profileId) {
            throw IllegalStateException("Profile does not match held transaction lock")
        }
        held.lifecycle.release(
            releaseLock = { held.lock?.release() },
            closeStream = held.closeDescriptor,
            removeOwnership = {
                check(heldProfileTransactionLocks.remove(transactionId, held)) {
                    "Held profile transaction lock ownership changed during release"
                }
            }
        )
        return true
    }

    /**
     * Runs a synchronous native operation with a duplicate of the exact
     * caller-held profile lock descriptor. The original FileLock and stream
     * remain owned by this Activity and stay alive for the entire callback.
     * The duplicate is closed on every exit path.
     */
    @Synchronized
    private fun <T> withVerifiedHeldProfileTransactionLock(
        profileId: String,
        transactionId: String,
        operation: (java.io.FileDescriptor) -> T
    ): T {
        validateProfileTransactionIdentifiers(profileId, transactionId)
        val held = heldProfileTransactionLocks[transactionId]
            ?: throw IllegalStateException("Transaction lock is not held by this process")
        val stream = held.stream
            ?: throw IllegalStateException("Held profile lock descriptor has no FileOutputStream owner")
        if (held.profileId != profileId || held.lifecycle.lockHeld.not() ||
            held.lock?.isValid != true || !stream.channel.isOpen) {
            throw IllegalStateException("Held profile transaction lock is invalid")
        }

        val directory = stagingDirectory()
        val lockFile = safeChild(directory, "profile_" + profileId, ".transaction.lock")
        val pathStat = Os.lstat(lockFile.path)
        val originalStat = Os.fstat(stream.fd)
        if ((pathStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
            (originalStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
            pathStat.st_dev != originalStat.st_dev ||
            pathStat.st_ino != originalStat.st_ino) {
            throw IllegalStateException("Held profile transaction lock path changed identity")
        }

        val duplicate = Os.dup(stream.fd)
        try {
            val duplicateStat = Os.fstat(duplicate)
            if ((duplicateStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                duplicateStat.st_dev != originalStat.st_dev ||
                duplicateStat.st_ino != originalStat.st_ino ||
                held.lock?.isValid != true || !stream.channel.isOpen) {
                throw IllegalStateException("Duplicated profile transaction lock descriptor changed identity")
            }
            return operation(duplicate)
        } finally {
            Os.close(duplicate)
        }
    }

    /**
     * Read-only native verification of the duplicated caller-held lock descriptor.
     * Result: [status, errno, descriptor device, descriptor inode, path matched].
     */
    @Suppress("unused")
    private fun verifyHeldProfileLockDescriptorReadOnly(
        profileId: String,
        transactionId: String
    ): LongArray = withVerifiedHeldProfileTransactionLock(
        profileId, transactionId
    ) { duplicate ->
        System.loadLibrary("money_manager_restore_fs")
        ParcelFileDescriptor.dup(duplicate).use { parcelDescriptor ->
            nativeVerifyHeldProfileLockDescriptor(
                parcelDescriptor.fd, noBackupFilesDir.canonicalPath, profileId
            )
        }
    }

    /**
     * Executes one descriptor-relative directory rename only while this
     * Activity owns the exact profile transaction lock. Parent kinds:
     * 0 = filesDir/private_receipts, 1 = noBackupFilesDir/restore_staging.
     * This primitive is not a complete restore transaction or journal step.
     */
    @Suppress("unused")
    private fun renameReceiptsDirectoryNoReplaceWithHeldLock(
        profileId: String,
        transactionId: String,
        originalName: String,
        selectedName: String,
        sourceParentKind: Int,
        expectedCanonicalDevice: Long,
        expectedCanonicalInode: Long,
        expectedStagingDevice: Long,
        expectedStagingInode: Long,
        expectedSourceDevice: Long,
        expectedSourceInode: Long
    ): LongArray = withVerifiedHeldProfileTransactionLock(
        profileId, transactionId
    ) { duplicate ->
        require(sourceParentKind in 0..1) { "Invalid receipts source parent selector" }
        require(Regex("^[A-Za-z0-9_-]{1,120}$").matches(originalName) &&
            Regex("^[A-Za-z0-9_-]{1,120}$").matches(selectedName) &&
            originalName != profileId && selectedName != profileId &&
            originalName != selectedName) {
            "Invalid generated receipts directory names"
        }
        val sourceName = if (sourceParentKind == 0) profileId else selectedName
        val destinationName = if (sourceParentKind == 0) originalName else profileId
        System.loadLibrary("money_manager_restore_fs")
        val inspection = inspectReceiptsDirectoryEntriesDescriptorRelative(
            profileId, originalName, selectedName
        )
        check(inspection.size == 22 && inspection[0] == 0L &&
            inspection[1] == 0L && inspection[6] == 1L &&
            inspection[19] == 1L && inspection[20] == 1L &&
            inspection[21] == 1L) {
            "Receipts directory preflight inspection failed"
        }
        check(inspection[2] == expectedCanonicalDevice &&
            inspection[3] == expectedCanonicalInode &&
            inspection[4] == expectedStagingDevice &&
            inspection[5] == expectedStagingInode) {
            "Receipts parent identity differs from coordinator preflight"
        }
        val sourceSlot = if (sourceParentKind == 0) 7 else 15
        val sourceDeviceSlot = sourceSlot + 1
        val sourceInodeSlot = sourceSlot + 2
        check(inspection[sourceSlot] == 1L &&
            inspection[sourceDeviceSlot] == expectedSourceDevice &&
            inspection[sourceInodeSlot] == expectedSourceInode) {
            "Expected source receipts directory is missing or unsafe"
        }
        ParcelFileDescriptor.dup(duplicate).use { parcelDescriptor ->
            nativeRenameReceiptsDirectoryNoReplace(
                parcelDescriptor.fd,
                filesDir.canonicalPath,
                noBackupFilesDir.canonicalPath,
                profileId,
                originalName,
                selectedName,
                sourceParentKind,
                sourceName,
                0,
                destinationName,
                expectedCanonicalDevice,
                expectedCanonicalInode,
                expectedStagingDevice,
                expectedStagingInode,
                expectedSourceDevice,
                expectedSourceInode
            )
        }
    }

    /**
     * Mirrors the exact successor rules for the receipts-installation journal
     * boundary. Native append verifies the byte-exact previous line; this
     * validates the proposed JSON state transition before native code can append.
     */
    private fun validateReceiptsTransactionJournalTransitions(
        profileId: String,
        intentPrevious: String,
        intentNext: String,
        completeNext: String,
        manualBeforeNext: String,
        manualAfterNext: String
    ) {
        fun decode(snapshot: String): JSONObject {
            val value = JSONObject(snapshot)
            val expectedKeys = setOf(
                "v", "profile_id", "marker_path", "marker_sha256", "choice",
                "phase", "completed_operations", "in_flight_operation", "last_error_code"
            )
            check(value.keys().asSequence().toSet() == expectedKeys &&
                value.length() == 9 && value.getInt("v") == 1)
            check(value.optString("profile_id") == profileId)
            check(value.optString("marker_path").startsWith("/"))
            check(Regex("^[0-9a-f]{64}$").matches(value.optString("marker_sha256")))
            check(value.optString("choice").isNotEmpty())
            return value
        }
        fun operations(value: JSONObject): List<String> {
            val array = value.getJSONArray("completed_operations")
            return List(array.length()) { index -> array.getString(index) }
        }
        fun noError(value: JSONObject) = value.isNull("last_error_code")
        fun validError(value: JSONObject): Boolean {
            val error = value.optString("last_error_code")
            return Regex("^[A-Z0-9_]{1,64}$").matches(error)
        }

        val previous = decode(intentPrevious)
        val intent = decode(intentNext)
        val complete = decode(completeNext)
        val manualBefore = decode(manualBeforeNext)
        val manualAfter = decode(manualAfterNext)
        val commonKeys = listOf("profile_id", "marker_path", "marker_sha256", "choice")
        for (candidate in listOf(intent, complete, manualBefore, manualAfter)) {
            commonKeys.forEach { key ->
                check(candidate.getString(key) == previous.getString(key)) {
                    "Journal transition identity changed: $key"
                }
            }
        }
        val preserved = listOf("preserveLiveDatabase", "preserveLiveReceipts")
        check(previous.optString("phase") == "liveReceiptsPreserved" &&
            operations(previous) == preserved &&
            previous.isNull("in_flight_operation") && noError(previous)) {
            "Journal is not at the verified live-preservation boundary"
        }
        check(intent.optString("phase") == "liveReceiptsPreserved" &&
            operations(intent) == preserved &&
            intent.optString("in_flight_operation") == "installSelectedReceipts" &&
            noError(intent)) {
            "Invalid selected-receipts write-ahead intent"
        }
        check(complete.optString("phase") == "selectedReceiptsInstalled" &&
            operations(complete) == preserved + "installSelectedReceipts" &&
            complete.isNull("in_flight_operation") && noError(complete)) {
            "Invalid selected-receipts completion snapshot"
        }
        check(manualBefore.optString("phase") == "manualRecoveryRequired" &&
            operations(manualBefore) == preserved &&
            manualBefore.isNull("in_flight_operation") && validError(manualBefore)) {
            "Invalid pre-intent manual-recovery snapshot"
        }
        check(manualAfter.optString("phase") == "manualRecoveryRequired" &&
            operations(manualAfter) == preserved &&
            manualAfter.optString("in_flight_operation") == "installSelectedReceipts" &&
            validError(manualAfter)) {
            "Invalid post-intent manual-recovery snapshot"
        }
    }

    /**
     * Private synchronous bridge into the shared C/O/S transaction coordinator.
     * The caller must supply the four exact Dart journal transitions; this
     * method does not expose the operation through Flutter MethodChannel.
     * Result: [status, errno, lastPhase, mutationStarted, lockDisposition].
     */
    @Suppress("unused")
    private fun runReceiptsDirectoryTransactionWithHeldLock(
        profileId: String,
        transactionId: String,
        journalFileName: String,
        originalName: String,
        selectedName: String,
        intentPrevious: String,
        intentNext: String,
        completePrevious: String,
        completeNext: String,
        manualBeforePrevious: String,
        manualBeforeNext: String,
        manualAfterPrevious: String,
        manualAfterNext: String
    ): LongArray = withVerifiedHeldProfileTransactionLock(
        profileId, transactionId
    ) { duplicate ->
        require(Regex("^[A-Za-z0-9_-]{1,120}\\.txn\\.jsonl$").matches(journalFileName)) {
            "Invalid generated transaction journal filename"
        }
        require(Regex("^[A-Za-z0-9_-]{1,120}$").matches(originalName) &&
            Regex("^[A-Za-z0-9_-]{1,120}$").matches(selectedName) &&
            originalName != profileId && selectedName != profileId &&
            originalName != selectedName) {
            "Invalid generated receipts directory names"
        }
        val snapshots = listOf(
            intentPrevious, intentNext, completePrevious, completeNext,
            manualBeforePrevious, manualBeforeNext, manualAfterPrevious, manualAfterNext
        )
        require(snapshots.all {
            it.isNotEmpty() && it.length <= 16 * 1024 &&
                !it.contains('\n') && !it.contains('\r')
        }) { "Invalid encoded transaction journal transition" }

        validateReceiptsTransactionJournalTransitions(
            profileId, intentPrevious, intentNext, completeNext,
            manualBeforeNext, manualAfterNext
        )
        System.loadLibrary("money_manager_restore_fs")
        ParcelFileDescriptor.dup(duplicate).use { parcelDescriptor ->
            nativeRunReceiptsDirectoryTransaction(
                parcelDescriptor.fd,
                filesDir.canonicalPath,
                noBackupFilesDir.canonicalPath,
                profileId,
                transactionId,
                journalFileName,
                originalName,
                selectedName,
                intentPrevious,
                intentNext,
                completePrevious,
                completeNext,
                manualBeforePrevious,
                manualBeforeNext,
                manualAfterPrevious,
                manualAfterNext
            )
        }
    }

    private fun stagingDirectory(): File {
        val directory = File(noBackupFilesDir, "restore_staging")
        if (!directory.exists() && !directory.mkdir()) {
            throw IllegalStateException("Unable to create private restore staging directory")
        }
        if (!directory.isDirectory || directory.canonicalFile.parentFile != noBackupFilesDir.canonicalFile) {
            throw IllegalStateException("Invalid private restore staging directory")
        }
        return directory.canonicalFile
    }

    private fun safeChild(directory: File, name: String, suffix: String): File {
        if (!Regex("^[A-Za-z0-9_-]{1,120}" + Regex.escape(suffix) + "$").matches(name)) {
            throw IllegalArgumentException("Invalid generated staging filename")
        }
        val child = File(directory, name)
        if (child.canonicalFile.parentFile != directory) {
            throw IllegalArgumentException("Staging path escaped private directory")
        }
        return child
    }

    private fun isRegularFileNoFollow(file: File): Boolean {
        val stat = Os.lstat(file.path)
        return (stat.st_mode and OsConstants.S_IFMT) == OsConstants.S_IFREG
    }

    private fun syncDirectory(directory: File) {
        val fd = Os.open(directory.path, OsConstants.O_RDONLY or O_DIRECTORY_FLAG, 0)
        try {
            Os.fsync(fd)
        } finally {
            Os.close(fd)
        }
    }

    private fun entryFacts(file: File): Map<String, Boolean> {
        return try {
            val stat = Os.lstat(file.path)
            mapOf(
                "exists" to true,
                "regular" to ((stat.st_mode and OsConstants.S_IFMT) == OsConstants.S_IFREG)
            )
        } catch (error: android.system.ErrnoException) {
            if (error.errno == OsConstants.ENOENT) {
                mapOf("exists" to false, "regular" to false)
            } else {
                throw error
            }
        }
    }

    private fun inspectStagedPromotion(sourceName: String, destinationName: String): Map<String, Boolean> {
        val directory = stagingDirectory()
        val source = safeChild(directory, sourceName, ".stage")
        val destination = safeChild(directory, destinationName, ".ready")
        val sourceFacts = entryFacts(source)
        val destinationFacts = entryFacts(destination)
        return mapOf(
            "sourceExists" to (sourceFacts["exists"] == true),
            "sourceRegular" to (sourceFacts["regular"] == true),
            "destinationExists" to (destinationFacts["exists"] == true),
            "destinationRegular" to (destinationFacts["regular"] == true)
        )
    }

    private inner class AndroidJournalWriteOperations(
        private val fd: java.io.FileDescriptor,
        private val directory: File
    ) : DurableJournalWriteOperations {
        override fun write(bytes: ByteArray, offset: Int, length: Int): Int {
            return try {
                Os.write(fd, bytes, offset, length)
            } catch (error: android.system.ErrnoException) {
                if (error.errno == OsConstants.EINTR) {
                    throw JournalWriteInterruptedException(error)
                }
                throw error
            }
        }

        override fun syncFile() {
            Os.fsync(fd)
        }

        override fun syncParentDirectory() {
            this@MainActivity.syncDirectory(directory)
        }
    }

    private inner class AndroidPromotionFileOperations : PromotionFileOperations {
        override fun inspectRegularFile(path: String): PromotionFileIdentity {
            val stat = Os.lstat(path)
            if ((stat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG) {
                throw IllegalArgumentException("Staged entry must be a regular file")
            }
            return PromotionFileIdentity(stat.st_dev, stat.st_ino)
        }

        override fun openAndSyncRegularFile(path: String): PromotionFileIdentity {
            val fd = Os.open(
                path,
                OsConstants.O_RDONLY or OsConstants.O_NOFOLLOW,
                0
            )
            FileInputStream(fd).use { input ->
                val stat = Os.fstat(input.fd)
                if ((stat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG) {
                    throw IllegalStateException("Opened staged source is not a regular file")
                }
                input.fd.sync()
                return PromotionFileIdentity(stat.st_dev, stat.st_ino)
            }
        }

        override fun createExclusiveLink(sourcePath: String, destinationPath: String) {
            // link() creates the destination atomically only when it is absent.
            Os.link(sourcePath, destinationPath)
        }

        override fun syncDirectory(directoryPath: String) {
            this@MainActivity.syncDirectory(File(directoryPath))
        }

        override fun unlinkIfIdentityMatches(
            path: String,
            expected: PromotionFileIdentity
        ) {
            val current = inspectRegularFile(path)
            check(current == expected) { "Staged source changed before unlink" }
            Os.remove(path)
        }
    }

    private fun promoteStagedFile(sourceName: String, destinationName: String): Boolean {
        val directory = stagingDirectory()
        val source = safeChild(directory, sourceName, ".stage")
        val destination = safeChild(directory, destinationName, ".ready")
        StagedPromotionCoordinator(AndroidPromotionFileOperations()).promote(
            source.path,
            destination.path,
            directory.path
        )
        return true
    }

    private fun syncStagedFile(name: String): Boolean {
        if (!Regex("^[A-Za-z0-9_-]{1,120}\\.stage$").matches(name)) {
            throw IllegalArgumentException("Invalid staged filename")
        }
        val directory = stagingDirectory()
        val file = safeChild(directory, name, ".stage")
        if (!isRegularFileNoFollow(file)) {
            throw IllegalStateException("Staged file is missing or unsafe")
        }
        val pathStat = Os.lstat(file.path)
        if ((pathStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG) {
            throw IllegalStateException("Staged file is missing or unsafe")
        }
        val fd = Os.open(file.path, OsConstants.O_RDONLY or OsConstants.O_NOFOLLOW, 0)
        FileInputStream(fd).use { input ->
            val openedStat = Os.fstat(input.fd)
            if ((openedStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                openedStat.st_dev != pathStat.st_dev ||
                openedStat.st_ino != pathStat.st_ino) {
                throw IllegalStateException("Opened staged file changed identity")
            }
            input.fd.sync()
        }
        syncDirectory(directory)
        return true
    }

    private data class ReceiptTreeSyncStats(
        var fileCount: Int = 0,
        var directoryCount: Int = 0,
        var totalBytes: Long = 0
    )

    private fun syncReceiptTreeEntry(entry: File, stats: ReceiptTreeSyncStats) {
        val stat = Os.lstat(entry.path)
        when (stat.st_mode and OsConstants.S_IFMT) {
            OsConstants.S_IFREG -> {
                stats.fileCount += 1
                stats.totalBytes += stat.st_size
                if (stats.fileCount > 10000 || stats.totalBytes > 2L * 1024L * 1024L * 1024L) {
                    throw IllegalStateException("Extracted receipt tree exceeds native sync limits")
                }
                val fd = Os.open(entry.path, OsConstants.O_RDONLY or OsConstants.O_NOFOLLOW, 0)
                try {
                    val openedStat = Os.fstat(fd)
                    if ((openedStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                        openedStat.st_dev != stat.st_dev ||
                        openedStat.st_ino != stat.st_ino) {
                        throw IllegalStateException("Receipt file changed identity before sync")
                    }
                    Os.fsync(fd)
                } finally {
                    Os.close(fd)
                }
            }
            OsConstants.S_IFDIR -> {
                stats.directoryCount += 1
                val children = entry.listFiles()
                    ?: throw IllegalStateException("Unable to enumerate extracted receipt directory")
                for (child in children) {
                    syncReceiptTreeEntry(child, stats)
                }
                val fd = Os.open(
                    entry.path,
                    OsConstants.O_RDONLY or O_DIRECTORY_FLAG or OsConstants.O_NOFOLLOW,
                    0
                )
                try {
                    val openedStat = Os.fstat(fd)
                    if ((openedStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFDIR ||
                        openedStat.st_dev != stat.st_dev ||
                        openedStat.st_ino != stat.st_ino) {
                        throw IllegalStateException("Receipt directory changed identity before sync")
                    }
                    Os.fsync(fd)
                } finally {
                    Os.close(fd)
                }
            }
            else -> throw IllegalStateException("Extracted receipt tree contains a symlink or special entry")
        }
    }

    private fun syncExtractedReceiptTree(directoryName: String): Map<String, Any> {
        if (!Regex("^[A-Za-z0-9_-]{1,80}_receipts_extracted$").matches(directoryName)) {
            throw IllegalArgumentException("Invalid extracted receipt directory name")
        }
        val root = stagingDirectory()
        val tree = safeChild(root, directoryName, "_receipts_extracted")
        val rootStat = Os.lstat(tree.path)
        if ((rootStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFDIR) {
            throw IllegalStateException("Extracted receipt root is not a real directory")
        }
        val stats = ReceiptTreeSyncStats()
        syncReceiptTreeEntry(tree, stats)
        syncDirectory(root)
        return mapOf(
            "fileCount" to stats.fileCount,
            "directoryCount" to stats.directoryCount,
            "totalBytes" to stats.totalBytes
        )
    }

    private fun journalFile(directory: File, name: String): File {
        if (!Regex("^[A-Za-z0-9_-]{1,120}\\.txn\\.jsonl$").matches(name)) {
            throw IllegalArgumentException("Invalid transaction journal filename")
        }
        return safeChild(directory, name, ".txn.jsonl")
    }

    private fun withJournalLock(directory: File, name: String, action: (File) -> Any): Any {
        return DurableJournalProcessLock.withLock {
            val lock = safeChild(directory, "restore-journal.lock", ".lock")
            val lockFacts = entryFacts(lock)
            if (lockFacts["exists"] == true && lockFacts["regular"] != true) {
                throw IllegalStateException("Transaction journal lock is not a regular file")
            }
            val lockFd = Os.open(
                lock.path,
                OsConstants.O_CREAT or OsConstants.O_RDWR or OsConstants.O_NOFOLLOW,
                0x180
            )
            FileOutputStream(lockFd).use { lockStream ->
                val openedStat = Os.fstat(lockStream.fd)
                if ((openedStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG) {
                    throw IllegalStateException("Transaction journal lock is not a regular file")
                }
                // Bind the descriptor to the current directory entry. This also
                // handles first creation, where no pre-open inode existed.
                val currentPathStat = Os.lstat(lock.path)
                if ((currentPathStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                    currentPathStat.st_dev != openedStat.st_dev ||
                    currentPathStat.st_ino != openedStat.st_ino) {
                    throw IllegalStateException("Transaction journal lock path changed identity")
                }
                lockStream.channel.lock().use {
                    val lockedPathStat = Os.lstat(lock.path)
                    if ((lockedPathStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                        lockedPathStat.st_dev != openedStat.st_dev ||
                        lockedPathStat.st_ino != openedStat.st_ino) {
                        throw IllegalStateException("Transaction journal lock path changed while acquiring lock")
                    }
                    action(journalFile(directory, name))
                }
            }
            }
    }

    private fun createDurableJournal(name: String, contents: String): Boolean {
        val directory = stagingDirectory()
        return withJournalLock(directory, name) { journal ->
            val bytes = contents.toByteArray(StandardCharsets.UTF_8)
            if (bytes.isEmpty() || bytes.size > 16 * 1024 || !contents.endsWith("\n")) {
                throw IllegalArgumentException("Invalid initial journal snapshot")
            }
            val fd = Os.open(journal.path, OsConstants.O_WRONLY or OsConstants.O_CREAT or OsConstants.O_EXCL or OsConstants.O_NOFOLLOW, 0x180)
            try {
                FileOutputStream(fd).use { output ->
                    DurableJournalWriteCoordinator(
                        AndroidJournalWriteOperations(output.fd, directory)
                    ).append(bytes)
                }
            } catch (error: Exception) {
                // Preserve partial file as evidence. Never unlink or truncate.
                throw error
            }
            true
        } as Boolean
    }

    private fun readJournalBytesNoFollow(journal: File, expectedIdentity: Pair<Long, Long>? = null): ByteArray {
        val pathStat = Os.lstat(journal.path)
        if ((pathStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG) {
            throw IllegalStateException("Transaction journal is not a regular file")
        }
        val fd = Os.open(journal.path, OsConstants.O_RDONLY or OsConstants.O_NOFOLLOW, 0)
        FileInputStream(fd).use { input ->
            val openedStat = Os.fstat(input.fd)
            if ((openedStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                openedStat.st_dev != pathStat.st_dev ||
                openedStat.st_ino != pathStat.st_ino ||
                (expectedIdentity != null &&
                    (openedStat.st_dev != expectedIdentity.first ||
                        openedStat.st_ino != expectedIdentity.second))) {
                throw IllegalStateException("Opened transaction journal changed identity")
            }
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                output.write(buffer, 0, count)
                if (output.size() > 1024 * 1024) {
                    throw IllegalStateException("Transaction journal exceeds 1 MiB")
                }
            }
            return output.toByteArray()
        }
    }

    private fun appendDurableJournal(name: String, expectedPreviousSnapshot: String, contents: String): Boolean {
        val directory = stagingDirectory()
        return withJournalLock(directory, name) { journal ->
            var expectedDevice: Long? = null
            var expectedInode: Long? = null
            DurableJournalAppendCoordinator(object : DurableJournalAppendOperations {
                override fun readCurrentJournal(): ByteArray {
                    val stat = try {
                        Os.lstat(journal.path)
                    } catch (error: Exception) {
                        throw IllegalStateException("Transaction journal is missing or unsafe", error)
                    }
                    if ((stat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG) {
                        throw IllegalStateException("Transaction journal is missing or unsafe")
                    }
                    expectedDevice = stat.st_dev
                    expectedInode = stat.st_ino
                    return readJournalBytesNoFollow(journal, Pair(stat.st_dev, stat.st_ino))
                }

                override fun appendDurably(bytes: ByteArray) {
                    val device = expectedDevice
                        ?: throw IllegalStateException("Journal identity was not captured")
                    val inode = expectedInode
                        ?: throw IllegalStateException("Journal identity was not captured")
                    val fd = Os.open(
                        journal.path,
                        OsConstants.O_WRONLY or OsConstants.O_APPEND or OsConstants.O_NOFOLLOW,
                        0
                    )
                    FileOutputStream(fd).use { output ->
                        val openedStat = Os.fstat(output.fd)
                        if ((openedStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG ||
                            openedStat.st_dev != device ||
                            openedStat.st_ino != inode) {
                            throw IllegalStateException("Opened transaction journal changed identity")
                        }
                        DurableJournalWriteCoordinator(
                            AndroidJournalWriteOperations(output.fd, directory)
                        ).append(bytes)
                    }
                }
            }).append(expectedPreviousSnapshot, contents)
            true
        } as Boolean
    }

    private fun readDurableJournal(name: String): ByteArray {
        val directory = stagingDirectory()
        return withJournalLock(directory, name) { journal ->
            if (!isRegularFileNoFollow(journal)) {
                throw IllegalStateException("Transaction journal is missing or unsafe")
            }
            readJournalBytesNoFollow(journal)
        } as ByteArray
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        quickEntryChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            quickEntryChannelName
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeQuickEntryRoute" -> result.success(consumeQuickEntryRoute())
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "getRestoreStagingDirectory" -> result.success(stagingDirectory().path)
                        "inspectAndroidDocumentsDirectoryParity" -> {
                            val candidate = call.argument<String>("documentsCandidatePath")
                                ?: throw IllegalArgumentException("Missing documentsCandidatePath")
                            val values = inspectDocumentsDirectoryParity(candidate)
                            if (values.size != 8) {
                                throw IllegalStateException("Invalid native parity result")
                            }
                            result.success(mapOf(
                                "status" to values[0].toInt(),
                                "errorNumber" to values[1].toInt(),
                                "trustedDeviceId" to values[2],
                                "trustedInode" to values[3],
                                "candidateDeviceId" to values[4],
                                "candidateInode" to values[5],
                                "sameDirectoryObject" to (values[6] == 1L),
                                "comparisonAvailable" to (values[7] == 1L)
                            ))
                        }
                        "acquireProfileReceiptsTransactionLock" -> {
                            val profileId = call.argument<String>("profileId")
                                ?: throw IllegalArgumentException("Missing profileId")
                            val transactionId = call.argument<String>("transactionId")
                                ?: throw IllegalArgumentException("Missing transactionId")
                            result.success(acquireProfileTransactionLock(profileId, transactionId))
                        }
                        "releaseProfileReceiptsTransactionLock" -> {
                            val profileId = call.argument<String>("profileId")
                                ?: throw IllegalArgumentException("Missing profileId")
                            val transactionId = call.argument<String>("transactionId")
                                ?: throw IllegalArgumentException("Missing transactionId")
                            result.success(releaseProfileTransactionLock(profileId, transactionId))
                        }
                        "createDurableTransactionJournal" -> {
                            val name = call.argument<String>("name") ?: throw IllegalArgumentException("Missing journal name")
                            val contents = call.argument<String>("contents") ?: throw IllegalArgumentException("Missing journal contents")
                            result.success(createDurableJournal(name, contents))
                        }
                        "appendDurableTransactionJournal" -> {
                            val name = call.argument<String>("name") ?: throw IllegalArgumentException("Missing journal name")
                            val previous = call.argument<String>("expectedPreviousSnapshot") ?: throw IllegalArgumentException("Missing previous snapshot")
                            val contents = call.argument<String>("contents") ?: throw IllegalArgumentException("Missing journal contents")
                            result.success(appendDurableJournal(name, previous, contents))
                        }
                        "readDurableTransactionJournal" -> {
                            val name = call.argument<String>("name") ?: throw IllegalArgumentException("Missing journal name")
                            result.success(readDurableJournal(name))
                        }
                        "syncStagedFile" -> {
                            val name = call.argument<String>("name")
                                ?: throw IllegalArgumentException("Missing staged filename")
                            result.success(syncStagedFile(name))
                        }
                        "syncExtractedReceiptTree" -> {
                            val name = call.argument<String>("name")
                                ?: throw IllegalArgumentException("Missing extracted receipt directory name")
                            result.success(syncExtractedReceiptTree(name))
                        }
                        "inspectStagedPromotion" -> {
                            val source = call.argument<String>("sourceName")
                                ?: throw IllegalArgumentException("Missing sourceName")
                            val destination = call.argument<String>("destinationName")
                                ?: throw IllegalArgumentException("Missing destinationName")
                            result.success(inspectStagedPromotion(source, destination))
                        }
                        "promoteStagedFileNoReplace" -> {
                            val source = call.argument<String>("sourceName")
                                ?: throw IllegalArgumentException("Missing sourceName")
                            val destination = call.argument<String>("destinationName")
                                ?: throw IllegalArgumentException("Missing destinationName")
                            result.success(promoteStagedFile(source, destination))
                        }
                        "getRestoreFilesystemCapabilities" -> result.success(
                            mapOf(
                                "platform" to "android",
                                "platformVersion" to Build.VERSION.RELEASE,
                                "nativeBridgeAvailable" to true,
                                "atomicNoReplaceRename" to false,
                                "durableFileSync" to true,
                                "durableDirectorySync" to true,
                                "nativeExclusiveLock" to true
                            )
                        )
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("RESTORE_FS_OPERATION_FAILED", error.message ?: "Filesystem operation failed", null)
                }
            }
    }
}
