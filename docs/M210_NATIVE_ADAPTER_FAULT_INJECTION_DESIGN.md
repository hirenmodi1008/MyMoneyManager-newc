# M210 Native Adapter Fault-Injection Design

## Status

Partially implemented in production source and test harnesses, but current-revision execution and platform verification remain outstanding. This document is both the design and acceptance record. Restore execution remains fail-closed.

## Objective

Exercise the same filesystem operation sequence used by the production Android and iOS restore adapters. A separate portable protocol simulator is useful supplementary coverage, but it is not evidence that Kotlin or Swift production code handles injected syscall failures correctly.

## Non-negotiable invariants

- Do not enable canonical database replacement, rollback execution, profile unlock, or recovery-artifact deletion.
- Preserve platform-specific promotion semantics. Android uses exclusive hard-link creation followed by directory sync, source unlink, and a second directory sync. iOS uses exclusive rename followed by destination identity validation and directory sync.
- Preserve no-follow opens and descriptor/path identity checks.
- Never truncate or delete a journal after a failed append. A partial tail remains evidence and must be rejected by the journal decoder.
- Failure injection must be available only to tests. Production builds must always use the real platform adapter.
- Tests must assert both the returned error and the on-disk state after each injected failure.

## Android design

### Existing production flow

MainActivity.promoteStagedFile currently performs:
1. Validate source and absent destination.
2. Os.lstat source and Os.open(O_RDONLY | O_NOFOLLOW).
3. Os.fstat descriptor identity check.
4. FileDescriptor.sync on the opened source.
5. Os.link(source, destination) for exclusive no-replace promotion.
6. Os.lstat destination and compare device/inode to opened source.
7. Sync containing directory.
8. Recheck source path identity.
9. Unlink source.
10. Sync containing directory again.

MainActivity.createDurableJournal and appendDurableJournal perform exclusive journal creation or locked append, descriptor identity validation, file sync, then parent-directory sync. Append failure must preserve any partial bytes and must not unlink or truncate the journal.

### Required seam

Introduce an internal Kotlin operations contract around the filesystem primitives used by the journal and promotion transaction. Keep path validation, ordering, identity comparisons, and error handling in a shared production coordinator that accepts the operations contract. The real Android implementation must delegate to android.system.Os and descriptor sync. Unit tests must inject a fake operations implementation into that same coordinator.

Do not merely wrap each syscall in a mock while leaving the production coordinator untested. The exact ordering and state transitions must live in code exercised by both production and tests.

### Test source set

The current android/app/build.gradle.kts has no unit-test dependencies or test runner configuration, and the repository has no android/app/src/test tree. Before adding tests, add only the minimal Kotlin/JUnit test dependencies and verify the generated Gradle wrapper and Android Gradle Plugin can resolve them in the hosted build. Do not add Robolectric unless a test genuinely requires Android framework classes. Prefer a pure Kotlin coordinator with a fake adapter so the core tests do not require an emulator.

Required Android failure cases:
- Source descriptor open or identity mismatch.
- Source file sync failure.
- Exclusive destination creation failure, including already-existing destination.
- Destination identity mismatch.
- First directory sync failure after destination creation.
- Source identity mismatch immediately before unlink.
- Source unlink failure.
- Final directory sync failure after source unlink.
- Journal short/partial write, write error, file sync failure, and directory sync failure.
- Competing appenders using the production lock/coordinator path, with exactly one accepted append for the same expected previous snapshot.

For each promotion failure, assert whether source and destination exist and whether both refer to the same inode. In particular, a failure after link but before source unlink must leave both names; a failure after unlink but before final directory sync must leave the destination and no source, while returning failure. Do not attempt an automatic rollback.

## iOS design

The repository tracks ios/Podfile and ios/Runner/AppDelegate.swift, but does not track ios/Runner.xcodeproj. scripts/verify_flutter.sh generates the standard Xcode project during the hosted build. The Podfile declares iOS 15.0.

Keep the test target deterministic without committing a generated Xcode project. The production promotion sequence is extracted into a pure Swift coordinator in AppDelegate.swift. A Swift operations protocol isolates filesystem operations; the production Darwin adapter delegates to POSIX, while host tests inject deterministic failures into the exact coordinator used by AppDelegate. The macOS CI runner compiles and runs these host tests, then separately builds the generated iOS Simulator app so the Darwin adapter is compiled as part of the real iOS target.

Preserve iOS promotion semantics: fsync(sourceFD), verify source identity, renamex_np(..., RENAME_EXCL), verify promoted destination identity, then sync directory. Unlike Android, the source is moved by rename and there is no hard-link/unlink two-phase sequence.

Required iOS failure cases:
- Source open, descriptor identity, or source fsync failure.
- Source identity recheck failure.
- Exclusive rename failure.
- Promoted destination identity mismatch.
- Directory sync failure after rename.
- Journal short writes, EINTR retry, zero-byte write, partial write failure, file sync failure, and directory sync failure.
- Concurrent journal writers under the production lock path.

## Validation gates

1. Unit tests call the same coordinator used by the production adapter.
2. Each injected boundary asserts resulting filesystem state and that no unsafe compensating action occurred.
3. Android Kotlin compilation and JUnit fault-injection tests pass on the hosted Android runner.
4. Swift host tests extract and compile the production journal and staged-promotion coordinators and pass on the hosted macOS runner; the iOS Simulator build separately compiles the production Darwin adapter.
5. Android and iOS promotion suites cover matching safety outcomes: success ordering, source identity mismatch, exclusive destination protection, promotion failure, destination identity mismatch, and directory-sync failure. Platform-specific syscall ordering remains explicit.
6. Existing Dart tests, portable native host tests, source-contract checks, Android APK build, and iOS simulator build remain green.
7. Device-level interruption and real power-loss behavior are recorded separately. Passing injected tests does not prove physical power-loss durability on every filesystem/device.

## Current source implementation and verification gaps (rechecked at PR HEAD 2026-12-09)

- Android now has production-shared `DurableJournalWriteCoordinator`, `DurableJournalAppendCoordinator`, and `StagedPromotionCoordinator` Kotlin classes. `MainActivity` supplies the real Android filesystem operations and delegates staged promotion to the coordinator.
- Android Gradle now includes JUnit 4.13.2, and `android/app/src/test` contains coordinator, append, process-lock and integration test classes. These tests are present but have not been confirmed running on the current PR HEAD.
- Android staged promotion preserves link + directory sync + source unlink + directory sync semantics. A failure after link does not attempt automatic compensation.
- iOS journal-write and staged-promotion coordinators are embedded in `AppDelegate.swift` behind injectable operation protocols. The Darwin adapter supplies production POSIX operations; the host runner extracts the same coordinator blocks and compiles separate Swift test executables.
- iOS host test source covers injected journal/promotion failures, but the host runner has not been confirmed passing on the current PR HEAD. The generated Xcode project remains untracked; the separate simulator build is still required to compile the production Darwin adapter.
- The portable C++ fault-core and Linux cross-process lock harness remain supplementary tests. They do not replace Kotlin/Swift production-coordinator tests.
- Existing Python source-contract tests remain static checks, not runtime fault-injection tests.
- Current PR workflow run `48307459292` was tied to the previously inspected commit `9a89d46a224b5dbabc2e7eae78ed4efdb857e156`; Android and formatter jobs failed without workflow steps, iOS remained queued, and no artifacts were produced. No workflow run was returned for the subsequent source/test/document commits at the time of inspection.
- No current-HEAD Kotlin/JUnit, Swift host, Flutter, Android APK, iOS Simulator or physical-device durability pass is claimed.

## Completion rule

Do not mark M210 complete or enable any destructive restore capability until every applicable gate above has independently passed with recorded evidence.

## M210 whole-directory transaction design review (2026-12-10)

Added the companion state-machine specification at `docs/M210_RECEIPTS_DIRECTORY_TRANSACTION_STATE_MACHINE.md`. It defines three distinct directory roles: canonical destination (C), preserved original generation (O), and selected staged generation (S). The forward sequence is write-ahead journal intent, C→O no-replace directory rename, affected-parent fsync and identity verification, then S→C no-replace directory rename, affected-parent fsync and identity verification, followed by final tree verification and durable terminal journal state. Rollback is explicitly a separate journaled state machine, not an exception-handler shortcut.

Important contract gap found during this review: the current Dart inspection result models only original and selected entries, while the actual transaction has three relevant directory entries (C/O/S). Before implementation, the inspection contract and crash-state classifier must expose all three kinds and identities; otherwise it cannot distinguish all interruption points without inference.

Source audit also confirmed:
- Android's C++ core already has reusable multi-component descriptor-relative traversal and dual-parent filesystem-device comparison helpers, but the JNI surface remains read-only and does not implement a directory transaction.
- Android and iOS receipt-tree sync still enumerate by path before no-follow opens.
- Existing profile-lock bridge methods can hold a lock across method calls, but no production coordinator enforces the full lock-held sequence.
- Android and iOS have file-level promotion only; neither has a whole-directory no-replace transaction adapter.

No native source or test files were changed in this design pass. No test/build/device result is claimed. The companion specification grants no execution authority; all installation, rollback, unlock and cleanup gates remain false.


## BUG-020 implementation update (2026-12-10)

The typed Dart read-only inspection model and its tests now represent all three physical entries (canonical C, preserved original O, selected staged S), per-entry device/inode identities, both parent identities, same-filesystem proof, descriptor-relative/no-follow evidence and descriptor revalidation. Physical states are derived as initial-ready, original-preserved, selected-installed, unsafe/unknown or unavailable. Only initial-ready with complete evidence is a preflight candidate. This does not grant mutation authority.

Commits: `32a433e` (contract), `ee7ab7e` (tests), `8fd3144` (unavailable classification).
Tests remain unexecuted. Android/iOS native adapters are still absent; all destructive capabilities remain disabled.


## M210 Android receipts-directory coordinator core (2026-12-10)

Added `android/app/src/main/cpp/restore_receipts_directory_transaction_core.h`, a shared orchestration core behind an injected `Operations` interface. It defines the exact ordered sequence for the C/O/S transaction and revalidates the original and selected directory identities plus both pinned parent device/inode identities after each rename. It does not accept filesystem paths.

The failure policy is deliberately conservative:
- Any journal append failure stops further journal appends and retains the profile lock, preserving a possible torn tail for manual inspection.
- A rename call that reports failure is treated as potentially ambiguous and classified as possible mutation.
- Failure after a rename never triggers automatic rollback or deletion.
- Manual-review journal failure and lock-release failure retain the lock and never report success.

Added a host fake-operations test file and included it in `tools/native_inspector_host_tests/run_host_tests.sh`. The tests are authored but NOT executed. This core is not yet wired to JNI/Kotlin and contains no production filesystem adapter; no directory operation was performed. Android/iOS install capability flags remain false.


## Android adapter audit correction (2026-12-10)

The existing transaction journal already records live database and live receipts preservation as two prior operations. Selected receipt installation is one journal operation with one in-flight intent snapshot and one completion snapshot. The two physical renames C→O and S→C belong inside that single operation. The shared C++ core was corrected to expose only the selected-receipts intent, selected-receipts completion and manual-review journal phases.

Android path roots are now grounded in source:
- C: `Context.filesDir/private_receipts/<profile UUID>`;
- O: generated sibling of C under `private_receipts`;
- S: generated child under `Context.noBackupFilesDir/restore_staging`.

The existing Kotlin profile `FileLock` is authoritative. JNI must validate a duplicate of the already-held lock descriptor; it must not acquire a second native lock. Journal appends must reuse the existing Kotlin durable append coordinator and its exact previous-snapshot check, partial-write loop, file sync and parent sync.

Bionic documents `renameat2` as available from API level 30. The Gradle app configuration uses `flutter.minSdkVersion`, so the actual minimum remains dependent on the Flutter toolchain. Resolve `renameat2` at runtime and fail closed when unavailable. Do not fall back to an overwrite-capable rename or copy/delete.

Detailed adapter contract: `docs/M210_ANDROID_RECEIPTS_DIRECTORY_JNI_ADAPTER_DESIGN.md`.
