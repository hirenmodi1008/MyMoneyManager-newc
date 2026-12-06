# Milestone 38: Native Receipts Directory Transaction Capability Contract

## Scope

This milestone defines the platform contract required before selected receipt directories can be installed safely. It does not implement the native operations, invoke a method channel, modify the filesystem, append a journal entry, or install receipts.

## Required native operations

1. Acquire a profile-scoped exclusive transaction lock. The lock must remain held across inspection, both directory renames, durability synchronization, and the caller's transaction decision. A lock that exists only during one method call is insufficient.
2. Inspect both transaction entries using descriptor-relative, no-follow operations. The native implementation must not follow symbolic links or trust a prior path-based check.
3. Preserve the existing canonical receipts directory with an atomic no-replace directory rename.
4. Promote the selected extracted receipts directory with an atomic no-replace directory rename.
5. Synchronize every affected parent directory after each rename. File synchronization alone is insufficient.
6. Release the transaction lock only after the transaction has reached a durable, explicitly classified state.

## Path and identity rules

- Dart supplies profile and transaction identifiers plus generated child names, never arbitrary filesystem paths.
- Native code derives the app-private staging root and canonical profile receipt root from trusted application-owned roots.
- Generated names must be validated as single path components. Reject separators, traversal, empty names, and name collisions.
- Inspect roots and children without following symbolic links. Reject links, special files, unexpected entry types, and path substitution.
- Verify filesystem identity before any rename. Fail closed if the directories are on different filesystems or identity cannot be established.
- Directory promotion must be atomic and no-replace. Do not emulate it with copy-and-delete or an overwrite-capable rename.

## Recovery inspection states

| State | Required handling |
|---|---|
| Original only | Candidate for a separately authorized continuation after all bindings are revalidated |
| Original and selected | Manual review; do not infer which rename happened |
| Selected only | Manual review; do not automatically complete or roll back |
| Neither | Manual review; preserve remaining evidence |
| Unsafe or unknown | Stop and require manual review |
| Unavailable | Stop and require manual review |

Inspection is read-only. No state authorizes automatic retry, deletion, overwrite, or journal completion.

## Platform-specific implementation requirements

### Android

The eventual Kotlin implementation must use native descriptor-relative operations with no-follow semantics for each path component, verify device/filesystem identity, provide an atomic no-replace directory rename primitive, hold a profile transaction lock across the entire operation, and fsync affected parent directory descriptors after each rename. Existing staging file promotion is not sufficient: it is limited to regular files in the private staging directory.

### iOS

The eventual Swift implementation must provide equivalent descriptor-relative no-follow traversal, filesystem identity checks, atomic no-replace directory rename, a transaction lock held for the complete operation, and fsync of affected parent directory descriptors after each rename. Existing staging file promotion is not sufficient.

## Current implementation boundary

The current Android and iOS bridges do not expose the complete directory transaction API described above. In particular, they do not provide the required canonical-directory promotion operation or a transaction lock whose lifetime spans the whole directory transaction. This milestone therefore adds only a typed Dart contract and design tests. It intentionally adds no platform channel methods and no executor.

## Verification

- Source-contract tests are included but were not run because the Flutter/Dart SDK is unavailable in this environment.
- Static source checks and ZIP integrity checks are performed when packaging this milestone.
- Android/iOS compilation, native filesystem behavior, device testing, crash injection, and power-loss durability remain unverified.
- No claim of race-free operation or power-loss safety is made.
