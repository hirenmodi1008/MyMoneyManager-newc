# M210: Whole Receipts-Directory Transaction State Machine

**Status:** Design review completed; native mutation adapters NOT implemented. This document grants no execution authority.
**Scope:** Replace one profile's canonical encrypted-receipts directory with an authenticated selected generation while preserving the previous generation and every recovery artifact.
**Non-goals:** Database replacement, key installation, profile unlock, automatic cleanup, or enabling restore.

## 1. Names and trust boundary

Use three distinct directory roles. The distinction is mandatory because the existing two-entry inspection shape cannot by itself describe the canonical destination and both transaction generations.

- **C (canonical):** the current profile receipts directory, derived natively from the trusted app-private profile root and validated profile UUID.
- **O (original-preserved):** a generated sibling name under the canonical parent where the old C is preserved.
- **S (selected-staged):** the authenticated extracted receipt generation under the trusted app-private staging root.

Dart may supply only a validated profile UUID, transaction ID, and generated single-component names for O and S. It must never supply absolute paths. Native code derives C and both trusted parents. Reject collisions among C, O and S, invalid components, unexpected file types, symlinks, special files, excessive depth/count/bytes, and any root/parent identity change.

Before any mutation, pin the trusted roots and parent directories with descriptors. Traverse each component relative to the pinned parent using no-follow directory opens and no-follow entry stats. Verify opened descriptor identity against the named edge and revalidate all pinned descriptors. Verify C's parent and S's parent have the same filesystem device identity. If any proof is unavailable, return unavailable and stop. No path-based fallback.

## 2. Initial state and durable forward sequence

Initial expected state is C=old directory, O=missing, S=new authenticated directory. Hold one profile-scoped exclusive native lock continuously from the first inspection until the transaction is durably classified and the caller has made its permitted decision.

1. **Preflight (read-only):** inspect C, O and S as three separate entries; require C and S to be real directories, O absent, all tree entries safe, and the canonical/staging parent filesystem identities equal. Record device/inode identities for C, S, both parents and the pinned roots.
2. **Journal intent:** durably append the exact `preserveOriginal` intent before renaming C. The journal must already have an exact initial prepared snapshot and valid successor history. Sync the journal file and its parent directory.
3. **Preserve old generation:** atomically rename C to O with no-replace semantics using pinned parent descriptors. Sync every affected parent directory after the rename. Reinspect O by descriptor and require its identity to equal the preflight C identity. Only then append the matching completion record durably.
4. **Journal intent:** durably append the exact `promoteSelected` intent before moving S.
5. **Install selected generation:** atomically rename S to C with no-replace semantics using pinned parent descriptors. Sync both affected parent directories (deduplicate only when their pinned identities prove they are the same directory). Reinspect C and require its identity to equal the preflight S identity. Reinspect O and require it still equals the preflight C identity. Then append the matching completion record durably.
6. **Final verification:** re-open and validate the installed C tree and preserved O tree descriptor-relatively. Verify profile binding and expected receipt inventory/fingerprints at the higher authenticated layer. Append terminal selected-generation completion only after all required directory syncs and reinspection succeed.
7. **Release:** release the profile lock only after a durable terminal state or an explicit durable manual-review state has been recorded. Lock-release failure is surfaced; it does not trigger cleanup.

## 3. Platform primitives

- **Android:** implement a production-shared native C++ transaction coordinator with an injected POSIX-operations seam. The Android adapter must use descriptor-relative `openat`, `fstatat(AT_SYMLINK_NOFOLLOW)`, `renameat2(RENAME_NOREPLACE)` (or a platform primitive proven to provide identical atomic no-replace directory semantics), `fsync`, and descriptor-relative enumeration. Check actual minSdk/NDK/Bionic support. If unavailable, fail closed; never emulate with copy/delete, link/unlink, or overwrite-capable rename.
- **iOS:** implement a production-shared Swift coordinator behind an injected operations protocol. Use pinned directory descriptors, `openat`/no-follow inspection, descriptor-relative enumeration, and `renameatx_np(RENAME_EXCL)` or a proven equivalent for directory moves. Sync every affected parent descriptor. Unsupported OS/filesystem behavior is unavailable, never a path-based fallback.
- Both adapters must derive canonical and staging roots internally, retain descriptors through each operation, verify device/inode/type identities before and after mutation, and close every descriptor on every exit path.
- A method-channel lock handle is not sufficient by itself. The coordinator must enforce that the same acquired profile lock is held for preflight, both renames, all syncs, all journal transitions and final classification. Reject unknown, reused, cross-profile or already-released handles.

## 4. Crash-state matrix

The inspector must report all three entries (C, O, S), their kinds and identities, parent identities, same-filesystem proof, and whether descriptor-relative no-follow inspection completed. A two-entry result that omits C is insufficient.

| Point of interruption | C | O | S | Required handling |
|---|---|---|---|---|
| Before first rename | old | missing | selected | Original preflight state; continuation only after journal and all identities are revalidated |
| After C→O, before its completion record | missing | old | selected | Manual review; reconcile exact journal intent and pinned identity evidence; no blind retry |
| After preserve completion, before S→C | missing | old | selected | Continuation may be designed only as a separate journal-authorized recovery action; not enabled by this contract |
| After S→C, before completion record | selected | old | missing | Manual review; never infer completion from names alone |
| After promote completion | selected | old | missing | Selected generation may be classified only after full reinspection and durable terminal record |
| During rollback | depends on last completed rename | old or missing | selected or missing | Manual review unless an explicit rollback state machine and journal transition prove the next operation |

Any unexpected kind, duplicate identity, cross-filesystem result, missing parent, symlink, special entry, partial journal tail, invalid journal prefix, identity mismatch, or unknown combination maps to unsafe/manual review. Inspection is read-only. It never authorizes automatic retry, overwrite, rollback, or deletion.

## 5. Rollback is a separate state machine

Do not treat rollback as an exception handler that blindly renames paths. It requires its own write-ahead intents, no-replace operations, parent syncs, descriptor-relative reinspection and crash matrix. The intended reverse sequence after a fully installed selected generation is: move C back to the selected staging name (no-replace + sync both parents), then move O back to C (no-replace + sync both parents), verifying identities after each step. If either destination exists or any identity differs, stop in manual review. Do not delete either generation. Rollback must not run until its own production-shared fault-injection suite and restart-reconciliation tests pass.

## 6. Production-shared fault-injection requirements

The tests must invoke the exact coordinator used by each platform's production adapter, not a separate simulator. Inject failure before and after each:
- lock acquire/identity verification and release;
- trusted-root open, each component open/stat/revalidation and tree enumeration;
- journal intent append, file sync and journal-parent sync;
- first no-replace rename, post-rename identity check and each affected-parent sync;
- second no-replace rename, post-rename identity check and each affected-parent sync;
- terminal journal append and final inspection.

For every injected point assert: returned status; C/O/S presence, type and inode identity; journal prefix and last durable state; lock ownership; parent sync calls; no overwrite; no unjournaled mutation; and no automatic deletion/compensation. Include competing processes, symlink/path substitution races, same- and cross-filesystem layouts, process termination at every boundary, and restart inspection. Host tests are supplementary; Android Bionic/NDK and iOS Darwin builds plus device tests remain separate gates.

## 7. Gate status

- Existing Dart contract and tests describe six abstract operations and fail-closed capability flags. They are design artifacts, not native evidence.
- Current Android C++ inspector has reusable multi-component traversal and dual-parent filesystem comparison primitives, but its JNI surface is read-only and does not implement the directory transaction.
- Current Kotlin/Swift bridges expose per-file promotion and receipt-tree sync. Receipt-tree enumeration remains path-based; neither bridge implements the full three-entry directory transaction.
- Existing profile lock methods can retain a native lock across method calls, but no production directory coordinator currently owns and enforces the full lock-held sequence.
- No Android/iOS native directory mutation adapter, production-shared directory transaction coordinator, or directory transaction fault-injection suite is implemented.
- Keep all receipt/database installation, rollback, unlock and cleanup execution flags false. This document is not approval to enable them.
