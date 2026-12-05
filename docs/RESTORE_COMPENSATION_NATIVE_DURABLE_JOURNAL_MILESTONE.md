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

Python source-contract suite passed. Dart/Flutter tests, Kotlin/Swift
compilation, platform builds, filesystem stress tests, and device-level
power-loss tests require SDK-equipped Android/iOS runners and remain pending.
