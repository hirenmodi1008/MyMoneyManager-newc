# M210 Native Adapter Fault-Injection Design

## Status

Design record only. This document does not claim that production fault injection has been implemented or tested. Restore execution remains fail-closed.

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

## Current verified gaps

- Android production methods call Os directly; no injectable operations contract exists.
- Android Gradle dependencies currently contain only core-library desugaring; no unit-test dependency is configured.
- No Android src/test directory is tracked.
- iOS journal and staged-promotion production coordinators now expose injectable operation contracts in AppDelegate.swift; the Darwin adapter remains the only production syscall implementation.
- The iOS host test runner extracts the production coordinators and compiles them with deterministic injected operations. The generated Xcode project remains untracked; the separate simulator build compiles the production Darwin adapter.
- The existing C++ JournalIo and PromotionIo harness is separate from production Kotlin/Swift adapters.
- Existing source-contract tests inspect source text and are not runtime fault-injection tests.

## Completion rule

Do not mark M210 complete or enable any destructive restore capability until every applicable gate above has independently passed with recorded evidence.