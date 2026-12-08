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
