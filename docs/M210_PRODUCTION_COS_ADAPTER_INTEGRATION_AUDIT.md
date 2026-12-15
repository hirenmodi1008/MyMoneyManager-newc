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


## 7. Correction: selected-generation staging components already exist (2026-12-15)

A broader recursive source-tree inspection found that the earlier section 6 and section 6J were incomplete. The repository already contains these preparation/staging components:

- `RestoreCompensationSelectedGenerationStagingAdapter`: copies the selected database and selected MMMRCPT1 receipt archive into generated `.stage` files under native private staging, verifies supplied fingerprints, and requests native staged-file sync.
- `RestoreCompensationSelectedReceiptsArchiveExtractionStager`: decodes MMMRCPT1 into an exclusive generated `<token>_receipts_extracted` directory under the prepared staging root; rejects unsafe/duplicate paths and symlinks/special entries during its inventory; verifies archive inventory and deterministic receipt manifest; retains partial output on failure.
- `RestoreCompensationSelectedReceiptsNativeDurabilityVerifier`: rechecks the extracted tree, calls the existing Android/iOS `syncExtractedReceiptTree` bridge, and verifies the manifest again.
- Additional preparation-only layers exist for final selected-generation integrity, evidence binding, journal append preparation/reconciliation, explicit receipts-step authorization, receipts installation preparation/readiness, executor preflight, and a design-only transaction designer.

### What remains missing

- The current `profile_restore_recovery_screen.dart` does not import or invoke the selected-generation staging adapter, archive extraction stager, native durability verifier, or the subsequent selected-receipts preparation/authorization chain. The code exists as separate components, but the production recovery UI does not orchestrate the chain.
- The selected-generation staging adapter only copies a caller-supplied receipt archive. It does not itself construct that MMMRCPT1 archive from the selected receipt directory. The producer/selection binding for that archive must be identified and proven.
- The extraction stager and durability verifier have separate calls. No single production orchestrator currently binds their reports to the six-snapshot journal intent and the selected generation evidence.
- Existing tests inspected for the extraction stager and selected-generation staging adapter are mainly report/source-contract checks; they do not demonstrate a full selected-source -> staged archive -> extracted directory -> native fsync workflow on real temporary directories. No tests were run during this audit.
- Even after this Dart chain is wired, Android production JNI C/O/S mutation and the matching iOS Darwin adapter remain absent. The exact production coordinator still does not invoke the portable C/O/S core.

### Corrected implementation order

1. Identify and verify the producer that converts the authenticated selected receipt directory into the exact MMMRCPT1 archive supplied to `RestoreCompensationSelectedGenerationStagingAdapter`. Bind source path, profile, transaction, count, bytes and manifest to the selected generation fingerprint; reject mismatches.
2. Add one explicit Dart orchestration boundary for the existing staging adapter -> extraction stager -> native durability verifier. Bind all three reports to the same transaction, profile, selected choice, generated names and six-snapshot journal head. Do not add any canonical mutation API to this boundary.
3. Add functional temp-directory tests for valid extraction, duplicate/traversal paths, truncated archive, pre-existing output directory, source archive mutation and retained partial output. Add MethodChannel tests for Android and iOS sync result validation. Execute these tests when a verified Flutter SDK is available; until then mark them unrun.
4. Continue the Android JNI and iOS Darwin C/O/S production adapter implementation and exact production-coordinator fault injection. The staging chain alone does not satisfy M210.

The earlier section 6J statement that no decoder/extraction stager exists is superseded by this correction. The accurate status is: **Dart staging components exist, but their complete production orchestration and selected archive producer binding are not verified or wired; native C/O/S mutation adapters remain missing.**


## 8. Selected MMMRCPT1 archive producer implemented (2026-12-15)

Added `RestoreCompensationSelectedReceiptsArchiveBuilder` and a focused functional test file.

- The builder serializes the selected receipt directory in the exact `MMMRCPT1` wire format consumed by `RestoreCompensationSelectedReceiptsArchiveStager`: 8-byte magic, big-endian uint32 entry count, then per entry big-endian uint32 UTF-8 path length, big-endian uint64 file length, normalized relative path, and raw file bytes.
- It requires the selected source directory inventory to match the authenticated generation fingerprint (file count, total bytes and deterministic manifest SHA-256) before writing.
- It re-hashes each file as it is copied and recomputes the full source inventory after serialization. Detected mismatch fails closed.
- It exclusively creates a new archive outside the selected source tree. Partial output is intentionally retained on failure. An ambiguous output close is not retried.
- The returned report binds profile ID, transaction filename, normalized source/archive paths, count, bytes, manifest, archive length/hash and an evidence digest. The report exposes no canonical mutation capability.
- Added temporary-directory tests for valid wire-format output, stale source fingerprint rejection, and rejecting output inside the source receipt tree.

**Remaining limitations:** the builder is not yet invoked by `profile_restore_recovery_screen.dart` or a single orchestration boundary. It uses Dart filesystem APIs and does not claim native directory durability; the existing staging adapter must copy and sync the archive, followed by extraction and native tree sync. The exact archive file path must be bound to the same selected choice and six-snapshot journal head by the orchestration layer. Android JNI and iOS Darwin C/O/S mutation adapters remain absent.

**Verification:** source changes and test source committed. Flutter SDK/runtime is not available in this work session; the new Dart tests, formatter, analyzer, repository test suite and platform builds have NOT been run. No test/build pass is claimed. Keep the destructive gate disabled.


## 9. Follow-up source review and BUG-001 priority correction (2026-12-15)

- A line-by-line review of the newly added archive builder/test found source-level issues before execution: the asynchronous manifest check needed an async method declaration, Dart string multiplication was invalid in test constants, and the manifest/test canonical separators needed to match the existing NUL/LF fingerprint contract. These were corrected in source. This review is not a substitute for Dart compilation or test execution.
- Re-read `PROJECT_MASTER_PLAN.md`, the active execution plan and bug register. The project rule explicitly requires P0/P1 core user-workflow defects to remain release gates and says restore-durability work must not displace their reproduction and repair. M210 remains active; M211 must not start.
- Highest-priority open user issue remains BUG-001 Master Password erase/retype on subsequent app launch. The existing test used direct text-input value replacement rather than a Backspace key event. Added a separate AppSessionGate existing-install regression that sends `LogicalKeyboardKey.backspace`, checks the controller value, replaces the password and verifies show/hide preservation.
- No Dart/Flutter SDK is installed in this environment (`dart` and `flutter` are not on PATH). The new and existing Flutter tests, formatter, analyzer and Android/iOS builds remain NOT RUN. Physical Pixel 6 Pro keyboard verification remains mandatory.
- Keep BUG-001 open until Flutter regression and Pixel device verification pass. Keep BUG-050 destructive restore gate disabled. PR #1 remains OPEN/DRAFT/UNMERGED; GitHub Actions remain unused.

## 10. Selected-generation staging orchestration boundary (2026-12-15)

- Added `RestoreCompensationSelectedGenerationStagingOrchestrator` to connect the previously separate selected-generation receipt archive builder, existing native private file staging adapter, final selected-generation integrity verifier and exact five-snapshot evidence binder.
- The first phase requires the selected plan's database/receipt source paths and fingerprints, an authenticated preserved-recovery readiness report, the explicit generation choice, and the exact five journal snapshots ending at `liveReceiptsPreserved`. It checks native bridge/file-sync/directory-sync capability before producing the archive, builds a generated MMMRCPT1 `.ready` archive under the native private staging root, stages the selected database and archive as generated `.stage` files, verifies both identities, runs final source/staged/canonical path integrity, and binds the exact plan plus journal history.
- The second phase accepts only a preparation envelope matching the bound profile, transaction, plan digest, staged archive path/hash/length, canonical receipt path, staging root and exact next journal-intent digest. It then invokes the existing archive extraction stager and native receipt-tree durability verifier, and reconciles their reports.
- The orchestrator exposes no canonical mutation, journal append, rollback, unlock or artifact deletion operation. It does not enable the destructive restore gate or claim a production C/O/S adapter exists.
- Added a fail-closed regression test proving a blocked readiness report is rejected before any native channel call. This test and the new orchestrator have NOT been compiled or executed because Dart/Flutter SDK is unavailable in this environment. Full happy-path fault injection and platform channel tests remain outstanding.
- Recovery UI is still not wired to call this orchestrator. Android production JNI C/O/S transaction adapter and matching iOS Darwin adapter remain absent. M210 remains open.
