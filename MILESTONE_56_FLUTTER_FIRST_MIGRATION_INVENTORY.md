# Milestone 56: Flutter-First Native Operation Migration Inventory

## Objective

Establish an auditable, operation-by-operation migration boundary for the
existing restore filesystem bridge. This milestone does not pretend that a
Dart path or a generic Python runtime can replace OS-level filesystem
guarantees.

## Inventory

The Dart migration plan now explicitly tracks these platform operations:

| Operation | Status |
|---|---|
| `getRestoreStagingDirectory` | Native implementation retained pending equivalent Flutter API |
| `inspectStagedPromotion` | Native implementation retained pending equivalent Flutter API |
| `promoteStagedFileNoReplace` | Native implementation retained pending equivalent Flutter API |
| `syncStagedFile` | Native implementation retained pending equivalent Flutter API |
| `syncExtractedReceiptTree` | Native implementation retained pending equivalent Flutter API |
| `getRestoreFilesystemCapabilities` | Native implementation retained pending equivalent Flutter API |
| `acquireProfileReceiptsTransactionLock` | Native implementation retained pending equivalent Flutter API |
| `releaseProfileReceiptsTransactionLock` | Native implementation retained pending equivalent Flutter API |
| `createDurableTransactionJournal` | Native implementation retained pending equivalent Flutter API |
| `appendDurableTransactionJournal` | Native implementation retained pending equivalent Flutter API |
| `readDurableTransactionJournal` | Native implementation retained pending equivalent Flutter API |
| `inspectAndroidDocumentsDirectoryParity` | Retired from the Dart call path in Milestone 55 |

The same 11 active operations were found in the Android `MainActivity` and
iOS `AppDelegate` bridge sources. The parity method remains in historical
Android source, but Dart no longer calls it. It is marked retired from the
active Dart call path, not claimed deleted from native source.

## Flutter and Python assessment

Dart `dart:io` supports ordinary file and directory access and file flushing,
but those APIs alone do not establish all guarantees required here:
- no-follow descriptor-relative traversal;
- atomic no-replace promotion with verified semantics;
- durable parent-directory sync;
- cross-process transaction locks held for the full transaction;
- serialized, append-only journal operations with crash-safe durability.

Python's standard library does not provide a portable Android/iOS app-level
replacement for these guarantees either. Embedding Python would not remove the
need for platform-specific filesystem primitives. Therefore no Python runtime
or wrapper was added.

## Safety boundary

The migration inventory is descriptive only. It cannot authorize any restore
operation. `mayExecuteReceiptsDirectoryTransaction` remains `false`.
No native code was deleted because those bridge methods still serve active
Dart callers. Deleting them before equivalent replacements and integration
tests exist would break existing restore/recovery behavior.

## Verification

- Static source inventory compared Dart bridge call names with Android and iOS
  platform-channel handlers.
- Added Flutter unit tests for inventory uniqueness, retirement state, and
  fail-closed transaction policy.
- Flutter tests were authored but not executed because Flutter/Dart SDKs are
  unavailable in this environment.
- Android/iOS builds and device tests were not run.
