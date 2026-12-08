# Native Durable Compensation Transaction Journal

## Implemented

Added platform-native journal primitives behind the existing restore filesystem
MethodChannel.

### Android
- Exclusive journal creation with `O_CREAT | O_EXCL | O_NOFOLLOW`.
- Append-only snapshots with `O_APPEND | O_NOFOLLOW`.
- Persistent OS file lock using `FileChannel.lock()`.
- File descriptor sync and parent-directory fsync after create and append.
- Bounded read through an `O_NOFOLLOW` file descriptor.
- Append uses an expected-previous-snapshot check while holding the native lock, preventing stale concurrent writers from silently appending out of order.\n- A partial record is preserved and rejected by the Dart decoder.

### iOS
- Exclusive journal creation with `O_CREAT | O_EXCL | O_NOFOLLOW`.
- Append-only snapshots with `O_APPEND | O_NOFOLLOW`.
- Persistent process lock using `flock`.
- File fsync and parent-directory fsync after create and append.
- Bounded read through an `O_NOFOLLOW` file descriptor.
- Append uses an expected-previous-snapshot check while holding the native lock, preventing stale concurrent writers from silently appending out of order.\n- A partial record is preserved and rejected by the Dart decoder.

### Dart
`NativeDurableCompensationTransactionJournalStore` implements
`CompensationTransactionJournalStore` using the native bridge. It validates
generated filenames, reads and validates bounded JSONL snapshots, checks
journal identity/history before append, and never truncates or repairs data.

## Platform-specific staged-promotion semantics (M210 audit)

The native promotion operations are intentionally not described as identical:

- Android uses `Os.link(source, destination)` to create a second name for the
  staged regular file without replacing an existing destination, syncs the
  containing directory, unlinks the source name, and syncs the directory again.
  This is a hard-link based promotion, not a rename. Android therefore reports
  `atomicNoReplaceRename: false` in its capability map. The operation must not
  be treated as satisfying a rename-specific requirement.
- iOS uses `renamex_np(source, destination, RENAME_EXCL)` and syncs the
  containing staging directory after the operation. Its capability map reports
  `atomicNoReplaceRename: true`. This is a platform-specific exclusive rename
  primitive and must be validated on supported iOS versions/devices before it
  is relied on for destructive installation.
- Both platforms report file sync, directory sync and native exclusive-lock
  support in source. These are implementation declarations, not proof of
  physical power-loss behavior on every device or filesystem.

A Python source-contract regression now guards the Android false / iOS true
capability distinction and the corresponding native primitives. It does not
replace Kotlin/Swift compilation, native runtime tests, fault injection or
device-level power-loss testing.

## Safety limits and integration status

- Journals are stored in the app-private restore staging directory.
- A single persistent lock serializes journal operations across transaction
  journal files in that directory.
- Existing portable `FileCompensationTransactionJournalStore` remains present
  for compatibility and testing.
- The new native store is not yet injected into the production recovery
  execution flow. Therefore rollback readiness still reports
  `journalDurablyPersisted: false`, and execution approval remains blocked.
- This milestone does not start restore transactions, replace canonical
  databases, unlock profiles, or delete recovery artifacts.

## Validation

The source-contract test file has been updated to cover descriptor identity and
resource lifetime checks. These Python tests have **not yet been executed** in
this M210 continuation. Dart/Flutter tests, Kotlin/Swift compilation, platform
builds, filesystem stress tests, deterministic native fault injection, and
device-level power-loss tests remain pending. Source inspection alone does not
prove runtime filesystem behavior or physical power-loss durability.


## Staged-promotion identity checks (M210 continuation)

- Android now opens the staged source with `O_NOFOLLOW`, validates the opened descriptor against the pre-open `lstat` device/inode, and syncs through that descriptor. After hard-link creation it verifies that the destination is the same regular-file inode as the pinned descriptor, syncs the directory, and rechecks the source name identity before unlinking it. A mismatch fails closed and leaves evidence in place.
- iOS now validates the opened staged-source descriptor against the inspected path, rechecks the source path immediately before `renamex_np(RENAME_EXCL)`, and verifies that the resulting destination is the same regular-file inode as the pinned descriptor before syncing the directory.
- Source-contract regression checks were added for both platform paths. Android implementation: `cabf84849626ddbb37beae8759c6923f3e47588b`; iOS implementation: `34c8cdb5fd60e4cf3fb9e3940f8ab8d2b33f2d5f`; tests: `0e2fb5d6c527a2e2f2b8ac895e8b68b2b07a7ee0`.
- These checks reduce path/descriptor substitution risk but do not constitute deterministic race testing or prove behavior under concurrent hostile filesystem mutation. The platform promotion calls remain path-based, and native compilation/runtime fault injection/device validation are still required before destructive restore can be enabled.


## Android extracted receipt-tree descriptor identity follow-up

The Android receipt-tree sync walk now mirrors the iOS per-entry descriptor
identity guard. After `Os.lstat` classifies a file or directory and the entry
is opened with `O_NOFOLLOW`, the code calls `Os.fstat` and requires the opened
descriptor's type, device, and inode to match the earlier path inspection
before `Os.fsync`. This rejects substitution between inspection and open for
each individual entry. The recursive enumeration remains path-based and is
not claimed immune to every concurrent namespace mutation. Kotlin/Android
compilation and runtime race tests have not been run.

## iOS extracted receipt-tree descriptor identity follow-up

The iOS receipt-tree sync walk previously used `lstat` to classify each
entry and then opened the path with `O_NOFOLLOW` before `fsync`, but did not
compare the opened descriptor's identity to the earlier path inspection.
The file and directory branches now call `fstat` after open and require the
opened descriptor to match the inspected entry's type, device, and inode
before syncing it. This rejects a path substitution between inspection and
open for the individual entry. It does not make the recursive path-based
enumeration immune to all concurrent namespace mutation; a descriptor-relative
tree walk and native race tests remain future work. Swift compilation and
runtime testing have not been run.

## Deterministic fault-injection foundation (M210 continuation)

A portable C++ test seam has been added under
`tools/native_inspector_host_tests/restore_fault_injection_core.h` with
injected journal and promotion operation interfaces.

- Journal append exercises short writes, `EINTR`, zero-byte writes, impossible
  oversized write counts, partial-write errors, file-sync failure,
  directory-sync failure, and rejects unterminated records.
  It deliberately preserves partial tails and does not attempt repair.
- Promotion exercises the required ordering: sync source, exclusive
  destination creation, directory sync, source removal, and final directory
  sync. Each of the five operation boundaries can be failed independently,
  and the fake filesystem state is checked after each interruption.
- The host runner now compiles and runs the directory-inspector test, the
  fault-injection protocol test, and a Linux cross-process journal-lock test.

**Important integration boundary:** this is a deterministic host-test
foundation for the durability protocol, not yet an injected syscall layer in
the production Kotlin or Swift filesystem implementations. It validates the
protocol helper against fake operations, not Android/iOS kernel behavior,
real concurrent processes, or power loss. Platform adapters still need to be
connected to an equivalent seam and tested on their native toolchains.


A Linux host integration test now starts two independent child processes
against one journal file. Both attempt to append against the same expected
previous snapshot while using `flock`, `O_APPEND`, and `fsync`; the test checks
that exactly one append succeeds and the other rejects the now-stale snapshot.
This validates the host Linux locking/append behavior only. It does not execute
the Android/iOS adapters or establish their filesystem semantics.
The concurrency test compiled and passed locally with C++17. The complete host
runner has not yet been executed.

The portable fault-core test and a separate targeted check for the two added
write guards were compiled and executed locally with C++17; those targeted
checks passed. The complete repository host-test runner, including the
existing directory-inspector test, has not yet been run. No Android/iOS native
compile, production-adapter fault injection, concurrent-writer test, or
device-level power-loss result is claimed.
