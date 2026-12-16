# M210 Android Receipts-Directory JNI Adapter Design

**Status:** Source audit and adapter boundary defined; JNI adapter NOT implemented; no directory mutation performed.
**Scope:** Connect the existing shared C++ receipts-directory coordinator to Android's trusted app-private roots, existing Kotlin profile lock and existing durable transaction journal.
**Safety:** This document grants no permission to expose or execute receipts installation.

## 1. Canonical and staging roots

The current Dart canonical profile path resolver establishes the live receipt directory as:

`getApplicationDocumentsDirectory()/private_receipts/<profile UUID>`

The Android documents-directory parity probe requires `getApplicationDocumentsDirectory()` to match `MainActivity.filesDir`. Therefore the native adapter's canonical parent is derived from `Context.filesDir/private_receipts`, and C is the validated profile UUID child.

The existing Android staging directory is derived from `Context.noBackupFilesDir/restore_staging`. The selected extracted receipt directory S is a generated child of that staging root. O is a generated sibling of C under `filesDir/private_receipts`.

Dart must provide only:
- canonical UUIDv4 profile ID;
- validated transaction ID;
- generated single-component O name;
- generated single-component S name;
- the already-prepared journal snapshot strings/digests required for the exact install operation.

Dart must not provide absolute filesystem paths. JNI receives the two trusted Context roots from the private MainActivity method and derives all children itself.

## 2. Parent identity and filesystem gate

Open `filesDir`, `private_receipts`, `noBackupFilesDir`, and `restore_staging` as pinned directory descriptors using no-follow flags. Open C and S relative to those descriptors. O remains a validated single-component name under the pinned canonical parent.

Capture both parent device/inode identities and verify the parent devices match. Revalidate both parent descriptors and their named edges before and after every rename. The two parent directories are not assumed to be the same directory, or even the same filesystem, merely because both are app-private.

If either root, child, parent identity, or same-filesystem proof is unavailable, stop before mutation. No canonical path string fallback is allowed.

## 3. Android no-replace rename availability

The Android Bionic status reference lists `renameat2` as a libc function introduced at API level 30 (Android 11). The app's Gradle configuration uses `flutter.minSdkVersion`, so the app minimum API is not fixed in the checked-in Gradle file.

Adapter requirements:
- resolve the `renameat2` symbol at runtime (or use another implementation with a separately proven equivalent contract);
- require `RENAME_NOREPLACE` for both directory renames;
- treat missing symbol, unsupported kernel/filesystem behavior, or any error as unavailable/manual review;
- do not use `rename()`, overwrite-capable rename, copy/delete, link/unlink, or path-based fallback;
- run device tests on the supported Android API range before enabling the adapter.

Reference: Android Bionic status, API-level availability of `renameat2`: https://android.googlesource.com/platform/bionic/+/a902a0d8767a84b0796e5a546070f2054035a1b2/docs/status.md

## 4. Existing profile lock integration

MainActivity already acquires a profile-scoped `java.nio.channels.FileLock` and stores its `FileOutputStream` and lock object in `heldProfileTransactionLocks`. It validates profile UUID, transaction ID, regular-file type, and lock-file device/inode identity.

Do not open a second independent lock in native code. The private Kotlin wrapper must:
1. require an existing held-lock map entry for the exact profile and transaction;
2. verify the lock object is still valid and the lock file descriptor identity still matches the lock path;
3. pass a duplicate of that held descriptor to JNI for identity verification only;
4. keep the original Kotlin FileLock alive for the complete synchronous JNI call;
5. release the lock only after JNI reports a durable completion or durable manual-recovery record;
6. retain the lock when JNI reports that a journal append outcome is uncertain or a torn journal tail may exist.

The C++ adapter must not claim it independently acquired or released the Java lock. Its adapter seam should verify the caller-held descriptor and report whether Kotlin must retain or release the lock after return. Cross-process exclusion remains provided by the existing OS FileLock.

## 5. Existing journal protocol integration

The existing `CompensationTransactionJournal` has a fixed operation sequence. Live-generation preservation already creates five snapshots and reaches `liveReceiptsPreserved`. The selected-receipts install operation is exactly:
- append one `installSelectedReceipts` in-flight intent (snapshot 6);
- perform the complete directory replacement C→O and S→C;
- append one completed `installSelectedReceipts` snapshot (snapshot 7).

The C++ coordinator must not append separate preserve and promote journal operations. Its phase enum now maps to the exact two install snapshots plus the existing `manualRecoveryRequired` state. The Android Kotlin `DurableJournalAppendCoordinator` validates the exact previous snapshot and the `DurableJournalWriteCoordinator` handles partial writes, file sync and journal-parent sync. Reuse those exact production coordinators rather than implementing a second journal format in C++.

The private Kotlin/JNI bridge must pass the expected previous snapshot and exact next snapshot for each journal transition, and call the existing durable append path. A failed or ambiguous append must not be followed by another append. A successfully written manual-recovery snapshot may preserve the in-flight operation and mark the transaction manual-recovery-required, as supported by the Dart journal protocol.

## 6. C++ core journal correction

The shared coordinator core uses only:
- `kInstallSelectedReceiptsIntent`;
- `kInstallSelectedReceiptsComplete`;
- `kManualReview`.

It no longer emits separate preserve-original and promote-selected journal records. The two directory renames are one `installSelectedReceipts` operation under the existing journal protocol. The host test asserts exactly two successful journal snapshots for this operation.

## 6C. Kotlin verified descriptor scope (authored, not wired)

`MainActivity` now contains a private synchronous helper, `withVerifiedHeldProfileTransactionLock`. It:
- resolves the held lock by transaction ID and checks the exact profile ID;
- requires a valid `FileLock` and open original stream/channel;
- compares the lock path's no-follow `lstat` identity with `fstat` on the original held descriptor;
- duplicates that exact descriptor with `Os.dup`, rechecks the duplicate's device/inode identity, and passes only the duplicate to a synchronous callback;
- closes the duplicate in `finally`, while retaining the original lock and stream in the held-lock map.

No current caller invokes this helper. There is no JNI method accepting the descriptor and no coordinator wiring. Kotlin compilation and Android device execution have not been performed. The helper is an isolated handoff seam only.

## 6B. Caller-owned profile lock boundary (authored, not wired)

The portable C++ coordinator no longer acquires or releases the Android profile lock. `Operations` verifies that the caller already holds the exact profile/transaction lock, and the coordinator returns an explicit `LockDisposition`:
- `kCallerMayRelease` only after the required durable terminal or manual-recovery snapshot has been appended successfully;
- `kCallerMustRetain` when a journal append is failed or ambiguous, or when the coordinator cannot safely classify the operation.

Kotlin remains the sole owner of the original `FileLock` and its stream. The future JNI wrapper must verify the matching held-lock map entry and descriptor identity before entering the coordinator, keep the original lock alive for the entire synchronous call, then release it only when the returned disposition permits. This contract does not yet implement the JNI descriptor handoff or change the held-lock map. It is not production integration.

## 6A. Exact journal snapshot handoff contract (authored, not wired)

The portable C++ coordinator now receives four explicit journal transitions in its immutable binding:
- install intent: expected snapshot 5 -> exact snapshot 6;
- install completion: expected snapshot 6 -> exact snapshot 7;
- manual recovery before install intent: snapshot 5 -> manual-recovery snapshot derived from snapshot 5;
- manual recovery after install intent: snapshot 6 -> manual-recovery snapshot derived from snapshot 6.

Each transition carries the exact expected previous encoded snapshot and exact next encoded snapshot supplied by the Dart/Kotlin layer. The C++ coordinator does not serialize or reconstruct Dart journal JSON. It selects the pre-intent or post-intent manual-recovery pair from its last durable progress state. Each pair is bounded to 16 KiB and must be non-empty and distinct.

The injected Operations seam accepts the complete transition object, not a phase enum alone. Host tests record and assert exact previous/next string pass-through. This is still a portable-core contract only: no Kotlin/JNI caller currently constructs these four pairs or invokes this coordinator. Do not treat this as production journal integration or enable installation.

## 6F. Focused host verification and runner correction (2026-12-14)

- Compiled the exact committed lock identity header and focused test source from the branch using `g++ -std=c++17 -Wall -Wextra -Werror -O2`.
- The focused binary executed successfully and printed: `PASS: held lock descriptor requires regular-file device/inode identity`.
- During review of the registered full host runner, found the new test invocation had two trailing backslashes before the newline. Corrected it to one shell line-continuation backslash in commit `34ad32e730321715c03650ea6b73c53453433f92`.
- Scope: only the isolated lock identity predicate test was executed. The complete native host runner, JNI/NDK build, Kotlin compile, Android API compatibility, Android device tests, Flutter suite and iOS checks remain unexecuted. This does not verify the JNI descriptor-field lookup or the full restore transaction.

## 6E. Host-testable lock identity predicate (authored, not executed)

The native descriptor probe now delegates regular-file and device/inode equality checks to the platform-independent `restore_lock_identity_core.h` predicate. A focused host test covers:
- matching regular-file device/inode identity;
- inode mismatch;
- device mismatch;
- symbolic-link rejection;
- directory descriptor rejection.

The test is registered in `tools/native_inspector_host_tests/run_host_tests.sh`. Its registration and source were inspected on the branch, but the runner has not been executed in this environment. This is source-level coverage only, not a passing test result.

## 6D. Read-only held-lock descriptor identity probe (authored, not built)

A private JNI method, `nativeVerifyHeldProfileLockDescriptor`, and an unused Kotlin wrapper were added. The wrapper enters the verified held-lock scope, passes its duplicate `FileDescriptor` to JNI, and supplies only the Context-derived `noBackupFilesDir` root and validated profile UUID.

The JNI probe receives a raw descriptor integer obtained through the public `ParcelFileDescriptor.dup(FileDescriptor).fd` API. Kotlin scopes that parcel descriptor with `use`, so the extra duplicate is closed after the synchronous JNI call. The original held `FileLock` and stream remain owned by Kotlin. This avoids reflection against private `java.io.FileDescriptor` fields.
- verifies the descriptor refers to a regular file with `fstat`;
- opens the fixed `restore_staging` child relative to the trusted root with `openat(O_DIRECTORY | O_NOFOLLOW)`;
- opens the exact generated `profile_<UUID>.transaction.lock` entry with `openat(O_NOFOLLOW)`;
- compares the held descriptor and named lock entry by device/inode, then rechecks the named entry with `fstatat(AT_SYMLINK_NOFOLLOW)`;
- returns a five-slot read-only result: status, errno, held descriptor device, held descriptor inode, and path-match flag.

This is a narrow identity probe only. It does not verify a transaction journal binding, does not run the C++ directory transaction coordinator, does not append a journal snapshot, and cannot authorize any filesystem mutation. The Kotlin wrapper is unused and is not registered on MethodChannel. The JNI bridge receives the raw descriptor integer through the public `ParcelFileDescriptor.dup(FileDescriptor).fd` API. It does not reflect on private `java.io.FileDescriptor` fields. The API handoff still requires Kotlin/NDK compilation and Android runtime validation; neither has been run.

## 7. Current implementation boundary

- Shared C++ coordinator core exists, with injected Operations.
- Host fault-injection test exists and is registered in the native host runner. It covers the two-snapshot journal protocol, UUID/name validation, tree-inspection gate, parent identity substitution and injected failures.
- Android JNI currently exposes only read-only path inspection and documents-directory identity comparison.
- Kotlin profile lock and durable journal append infrastructure already exist, but are not yet connected to the directory coordinator.
- No `renameat2(RENAME_NOREPLACE)` adapter exists in the project.
- The read-only JNI inspector already recursively enumerates each present C/O/S tree using `InspectTreeAt` and sets slot 21 (`fullTreeSafe`) only when all three inspections pass. This is evidence collection only; it is not wired into the C++ coordinator's production `Operations::Inspect` implementation.
- No Android build, host test, or device test has been executed for this new coordinator.

## 8. Next implementation slice

Implement a private JNI adapter that:
1. receives trusted Context roots, validated identifiers, the already-held lock descriptor, and exact journal snapshot data;
2. derives and pins canonical/staging parents and C/O/S;
3. verifies the caller-held lock descriptor without acquiring a second lock;
4. uses the existing Kotlin durable journal append path through a narrowly scoped callback or pre-bound operation adapter;
5. performs descriptor-relative no-follow tree inspection and runtime-resolved atomic no-replace directory rename;
6. syncs affected parent descriptors and revalidates the exact C/O/S and parent identities;
7. returns a structured result telling Kotlin whether to release or retain its held lock.

Do not register an installation MethodChannel method. Keep all Dart installation and rollback capability flags false until host tests, Android NDK build, Bionic API-range tests and device fault-injection tests pass.


## 9. Read-only JNI entry inspection slice (authored, not built)

Added a private JNI entry inspection method in `restore_fs_inspector.cpp` and a private, unused Kotlin wrapper in `MainActivity.kt`. It is not registered on Flutter MethodChannel and cannot mutate files or directories.

The probe derives only fixed roots from `filesDir` and `noBackupFilesDir`, then opens:
- `filesDir/private_receipts`;
- `noBackupFilesDir/restore_staging`.

It validates the profile UUIDv4 and generated leaf names, inspects C/O/S with `fstatat(AT_SYMLINK_NOFOLLOW)`, opens directory entries with `openat(O_NOFOLLOW)`, compares opened and named device/inode identity, records missing/directory/other/symlink/unknown kinds, compares the two parent `st_dev` values, and revalidates parent namespace edges and C/O/S entries across repeated observations.

The returned 22-slot evidence layout is documented beside the Kotlin declaration. Slot 21 (`fullTreeSafe`) is set to true only after `InspectTreeAt` recursively validates the canonical, original, and selected trees, rejecting symlinks, special entries, unsafe identities, namespace changes, and inspection errors. The probe can therefore produce recursive tree-safety evidence, but it remains read-only and is not yet decoded into the C++ coordinator's `Inspection` object or invoked through a production transaction adapter. It cannot authorize installation on its own.

No MethodChannel method, rename, journal append, cleanup, rollback, or profile unlock was added. JNI/Kotlin compilation and Android device execution have not been performed.


## 9A. Source-audit correction (2026-12-16)

An earlier paragraph in this document incorrectly stated that slot 21 `fullTreeSafe` is always false and that native receipt-tree enumeration does not exist. Re-inspection of the full current `restore_fs_inspector.cpp` shows that it already calls `InspectTreeAt` for C, O and S, and sets slot 21 to true only when all three recursive inspections succeed. The correction is limited to documenting existing read-only behavior. The remaining integration gap is decoding the 22-slot result into the coordinator's `Inspection` and invoking it from the lock-held production adapter; no directory mutation is implemented by this probe.

## 10. Android shared C/O/S coordinator adapter slice (source integrated, not built)

- Added `restore_receipts_directory_transaction_jni.cpp` to the Android CMake shared-library source list. It instantiates the existing portable `Run(Operations&, Binding)` coordinator rather than duplicating its state machine.
- The adapter validates the immutable four-transition binding, verifies the exact caller-held profile lock descriptor through the existing Kotlin/JNI read-only verifier, decodes the 22-slot C/O/S inspection evidence into the shared `Inspection`, and calls the existing private Kotlin durable-journal append method for the exact snapshot transitions.
- Journal snapshot strings remain delimiter-free in the portable core. The adapter adds exactly one newline to each next snapshot because Android's durable append coordinator requires newline-terminated records; the expected previous snapshot remains the exact delimiter-free JSON record.
- The adapter keeps the profile-lock transaction ID separate from the generated `.txn.jsonl` journal filename. It invokes the existing private Kotlin rename helper for each of the two no-replace directory moves, then reopens and identity-checks both fixed parent directories and fsyncs them before the shared coordinator advances.
- The Kotlin entry helper is private and marked unused; no Flutter MethodChannel installation method was registered. The helper returns the shared coordinator's status, errno, last phase, mutation flag and lock disposition. It does not release the original held lock itself.
- **Important limitation:** this is source integration only. The JNI adapter has not been compiled against Android NDK/Bionic, Kotlin has not been compiled, callbacks have not been exercised on-device, and no journal/rename fault-injection run has occurred. Do not advertise the Android C/O/S transaction as production-ready or change capability flags. iOS still lacks its matching coordinator adapter. Restore remains disabled.

### 10A. Journal successor validation and JNI callback name retention

- Before entering native code, the private Kotlin bridge parses all five proposed receipt-installation snapshots and checks the exact nine-key journal schema, profile/marker/choice continuity, the five-record preservation boundary, the `installSelectedReceipts` in-flight intent, its completion state, and both pre-/post-intent manual-recovery states.
- The C++ adapter still performs byte-exact previous-snapshot checks through the existing Kotlin durable append coordinator for each append. It adds a single newline to the next encoded JSON record because the Dart store's line format requires newline-delimited snapshots.
- Added release-shrinker keep rules for the private Kotlin callbacks resolved by JNI method names. This avoids depending on debug-only member names.
- These are source-level integration safeguards only. No Kotlin/NDK compile or release-shrinker run has verified the JVM signatures or keep rules yet.

### 10B. Coordinator-to-rename inspection identity binding correction

- A source audit found that the JNI coordinator's last accepted `Inspection` was not explicitly passed into the Kotlin rename helper. The helper performed a second fresh inspection and used those newly observed identities. That left a namespace substitution window between the coordinator's check and the helper's own check.
- Corrected the bridge so each coordinator rename call passes its exact canonical-parent, staging-parent and source-directory device/inode identities into Kotlin. Kotlin's fresh read-only inspection must match all six values before calling the native rename primitive. The native primitive independently reopens and checks those same expected identities, and the JNI adapter now checks the returned parent identities against the coordinator's expectations.
- The C++ adapter tracks the most recent shared-coordinator inspection. The preserve step binds the canonical source identity; the promote step binds the selected source identity from the post-preserve inspection.
- **Verification:** Source-level signature and argument-flow review only. Android NDK build, Kotlin compile, full native host runner, and device fault-injection remain unexecuted. This is a correction to the integration boundary, not proof of production readiness.
