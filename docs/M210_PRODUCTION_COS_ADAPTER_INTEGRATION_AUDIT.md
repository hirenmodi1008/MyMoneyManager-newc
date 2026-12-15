# M210 Production C/O/S Adapter Integration Audit

**Date:** 2026-12-15  
**Scope:** Exact PR branch source review of the Dart compensation journal, Android MethodChannel/JNI bridge, iOS MethodChannel/Darwin bridge, and portable C/O/S coordinator.  
**Result:** Production C/O/S directory transaction is still NOT WIRED on either platform. Destructive restore remains disabled.

## Confirmed production-path facts

### 1. The existing Dart compensation journal is a broader transaction protocol

`CompensationTransactionJournal` in `restore_compensation_transaction_protocol.dart` records the full compensation lifecycle: preserve live database, preserve live receipts, install selected receipts, install selected database, verify selected generation, and separate rollback operations. It stores versioned JSON snapshots as newline-delimited records. `isValidSuccessor` validates write-ahead intent, completion, rollback request, manual-review and terminal transitions.

`NativeDurableCompensationTransactionJournalStore` is used by the live-generation preservation executor. The native journal bridge supports exclusive creation, append with an exact previous-snapshot check, and bounded read. Android and iOS both fsync the journal file and its containing staging directory. Journal I/O is serialized by a journal-specific lock. That journal lock is not the profile transaction lock.

### 2. The current preservation executor does not produce the C/O/S selected directory

`RestoreCompensationLiveGenerationPreservationExecutor` writes the preserved database and receipt tree as two separate staged regular files, promotes them to `.ready` files, and verifies SHA-256. The receipt tree is serialized into an MMMRCPT1 bundle. This is preservation evidence only; it does not replace canonical data.

The portable C/O/S coordinator requires S to be a real selected receipt directory under the trusted staging parent, not the `.ready` receipt bundle. The restore/extraction path must therefore be traced and bound to a generated extracted-directory name before a production adapter can safely invoke the coordinator. Do not pass arbitrary absolute paths from Dart.

### 3. Android native bridge status

- `MainActivity` registers MethodChannel operations for profile lock acquire/release, durable journal create/append/read, staged-file sync, extracted-tree sync, staged-file inspection and staged-file promotion.
- The held-lock helper can duplicate and verify the exact currently-held Kotlin descriptor, but `verifyHeldProfileLockDescriptorReadOnly()` is private, unused, and not registered on MethodChannel.
- `nativeInspectReceiptsDirectoryEntries` is read-only. There is no JNI C/O/S mutation entry point.
- `restore_receipts_directory_transaction_core.h` defines the injected coordinator and calls `VerifyCallerHeldProfileLock`, but no production `Operations` implementation connects it to pinned directory descriptors, renameat2/no-replace, parent fsync, journal append and the exact held descriptor.
- Android staged-file promotion uses hard-link creation followed by source unlink, not directory rename. The capability map correctly reports `atomicNoReplaceRename: false`.

### 4. iOS native bridge status

- `AppDelegate.swift` registers profile lock acquire/release, durable journal create/append/read, staged-file sync, extracted-tree sync, staged-file inspection and staged-file promotion.
- Staged-file promotion uses path-based `renamex_np(RENAME_EXCL)` for one regular file. It is not a directory transaction.
- There is no matching held-lock descriptor verification method and no production C/O/S directory transaction coordinator invocation.
- Receipt-tree enumeration remains path-based, although individual opened entries are checked against their earlier lstat device/inode before fsync.

### 5. Safety boundaries

- The Dart native C/O/S capability contract remains false for implementation and Android/iOS verification.
- The legacy `BackupRestoreCommitCoordinator.commit` is blocked by `RestoreDestructiveExecutionGate` before its first validation or filesystem/database operation.
- Do not enable the gate, add a path-based fallback, acquire a second profile lock, treat the journal-only lock as the profile lock, or claim the portable fake-operations suite proves native filesystem behavior.

## Required implementation order

1. Trace the selected restore extraction output and prove the selected receipt directory is in the trusted staging parent. Define generated O/S names and bind them to the authenticated profile/transaction journal.
2. Define a single production-facing C/O/S request/result mapping that preserves the exact Dart journal snapshots and maps the C++ core's four journal edges to valid `CompensationTransactionJournal` successors. Reject incompatible history before any mutation.
3. Android: implement the JNI `Operations` adapter using the exact already-held Kotlin lock descriptor. Use pinned directory descriptors, descriptor-relative no-follow traversal, no-replace directory rename, same-filesystem proof, post-rename identity checks and fsync of every affected parent. The production MethodChannel entry must keep the Kotlin lock ownership record alive throughout the synchronous native call and honor caller-must-retain results.
4. iOS: implement the matching Darwin descriptor-relative adapter and lock-descriptor verification. Use the same request/result and journal transition semantics as Android.
5. Exercise the exact production coordinator and adapters with injected failures at lock verification, tree inspection, journal write/sync, each rename, each parent sync, post-rename inspection, completion journal append and lock release. Assert actual temporary-directory C/O/S identities and journal bytes.
6. Run platform-native compilation and repository test runners on the exact same HEAD, then Android APK and iOS Simulator builds, then device interruption tests. Only after all gates may destructive restore be reconsidered.

## Verification status

This audit is source inspection only. No Dart test, analyzer, Kotlin/JUnit/Gradle test, Android NDK/JNI build, Swift host runner, iOS Simulator build, APK, or device interruption test was executed in this audit. No test or build pass is claimed.


## 6. Selected backup receipt-directory handoff: additional source finding (2026-12-15)

The selected-backup path was traced through `BackupRestoreStager.stage` and `profile_backup_restore_screen.dart`:

- The authenticated backup archive is decoded into entries and written beneath the Dart temporary directory as `restore_<profileId>.stage`.
- Receipt files are materialized under the staged archive's ordinary relative path, expected by the legacy committer as `private_receipts/<profileId>/...`.
- The native C/O/S coordinator does not accept that temporary path. Its selected entry must be a generated direct child of the native app-private restore staging directory, and the portable core validates generated names.
- Android and iOS already expose a native `syncExtractedReceiptTree(name)` operation that accepts only a generated `<stem>_receipts_extracted` directory in native staging. It recursively syncs the extracted tree and staging parent, but it is currently only a MethodChannel capability. The Dart selected-backup flow does not call it or create that generated native-staging directory.
- The live-generation preservation executor's `MMMRCPT1` bundle is a separate preservation artifact. It is not the selected backup's ordinary staged directory and no existing decoder/adapter bridges it into C/O/S selected entry S.

Therefore there are currently two distinct receipt representations and roots:
1. Selected backup: Dart temporary `restore_<profileId>.stage/private_receipts/<profileId>`.
2. Preserved live generation: native staging `<transaction>_live_receipts.ready` containing an `MMMRCPT1` bundle.

Neither is yet wired as the selected directory S consumed by the C/O/S production coordinator. Do not point the native transaction at the Dart temporary path, pass the bundle file as a directory, or add an unverified path-based copy fallback.

### Required next integration boundary

Implement one explicit, bounded selected-receipt staging operation that:
- accepts only the already-authenticated backup stage and matching profile ID;
- validates the exact `private_receipts/<profileId>` subtree and rejects symlinks/special entries and unsafe relative names;
- creates a unique generated `<transaction>_receipts_extracted` directory exclusively under the native staging root;
- copies files without overwriting and verifies count, total bytes and a deterministic manifest digest against the authenticated selected generation;
- calls the existing native `syncExtractedReceiptTree` and requires a complete result;
- retains partial output and journal evidence on any ambiguous failure; no cleanup or automatic retry;
- returns only the generated directory name and verified tree identity to the later native C/O/S request.

This staging boundary is preparatory only. It must not mutate canonical receipt/database paths, unlock a profile, or enable destructive restore. The native C/O/S adapter and same-coordinator fault injection remain separate mandatory work.
