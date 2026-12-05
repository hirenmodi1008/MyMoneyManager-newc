# Milestone 39: Android and iOS Native Receipts Directory API Review

## Review outcome

**Neither platform currently satisfies the selected-receipts directory transaction contract.** This milestone records a source-level inventory and adds a typed audit artifact. It does not change Kotlin or Swift native code and does not add a live directory-swap method.

## Source-reviewed Android bridge

The checked-in `MainActivity.kt` exposes a Flutter method channel with staging-directory lookup, durable journal create/append/read, staged-file sync, extracted receipt-tree sync, staged-promotion inspection, staged-file no-replace promotion, and capability reporting.

The capability report currently states:
- `nativeBridgeAvailable: true`
- `atomicNoReplaceRename: false`
- `durableFileSync: true`
- `durableDirectorySync: true`
- `nativeExclusiveLock: true`

The journal lock is acquired inside the journal operation helper. It is not an exposed lock handle that can remain held across a multi-step receipts directory transaction. The staged promotion helper is restricted to generated `.stage` and `.ready` regular-file names within the private staging directory. It creates a destination hard link and then unlinks the source, so it is not an atomic rename operation. The capability report correctly does not advertise atomic no-replace rename. No canonical receipts directory promotion API is present.

## Source-reviewed iOS bridge

The checked-in `AppDelegate.swift` exposes equivalent staging, journal, sync, staged-promotion inspection, file promotion, and capability methods.

The iOS staged-file promotion uses `renamex_np` with `RENAME_EXCL`, synchronizes the staged file and staging directory, and is limited to a regular file under the private staging directory. This is a file-level operation, not a directory transaction. Its capability report currently states:
- `nativeBridgeAvailable: true`
- `atomicNoReplaceRename: true`
- `durableFileSync: true`
- `durableDirectorySync: true`
- `nativeExclusiveLock: true`

The reported no-replace capability describes the existing file-level staging promotion. It must not be interpreted as proof of canonical directory promotion. The journal lock is scoped to a journal helper call, not to the complete receipts directory transaction. No directory transaction inspection or canonical directory promotion API is present.

## Cross-platform gaps

| Requirement | Android | iOS |
|---|---|---|
| Native bridge exists | Yes | Yes |
| Durable file sync API | Present | Present |
| Durable directory sync API | Present | Present |
| Journal-scoped exclusive lock | Present | Present |
| Lock held across full directory transaction | Missing | Missing |
| No-replace regular-file promotion | Present via link then unlink | Present via exclusive rename |
| Atomic no-replace regular-file rename | No | Yes |
| No-replace canonical directory promotion | Missing | Missing |
| Descriptor-relative no-follow traversal for whole operation | Missing | Missing |
| Same-filesystem identity validation | Missing | Missing |
| Read-only interrupted directory transaction inspection | Missing | Missing |

The source contains path-based checks such as `lstat` followed by later path-based operations. These do not establish race-free, descriptor-relative traversal. No claim of TOCTOU resistance is made.

## API design decision

Do not add a receipts installation executor yet. The next native implementation work must first provide:
1. An opaque lock handle or native transaction session whose lock lifetime spans all operations.
2. Native-owned derivation of canonical profile and staging roots from validated profile/transaction identifiers.
3. Descriptor-relative, no-follow traversal and inspection.
4. Same-filesystem identity verification.
5. Atomic no-replace directory rename for both preservation and promotion.
6. Parent-directory synchronization after each rename.
7. Read-only interrupted-state inspection returning the six contract states from Milestone 38.
8. Explicit lock release and fail-closed error semantics.

The lock API must not be implemented as unrelated one-shot methods that each acquire and release their own lock. The caller must not supply arbitrary absolute paths.

## Verification boundary

- Review is based on checked-in Kotlin and Swift source inspection.
- Dart tests were added but not executed because Flutter/Dart SDK is unavailable.
- No Kotlin/Swift compilation, Android/iOS build, device test, concurrency test, crash injection, or power-loss test was run.
- This audit is a source inventory, not a runtime capability probe.


**No executor is included in this milestone.**
