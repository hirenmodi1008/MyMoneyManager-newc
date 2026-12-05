# Milestone 42: Descriptor-Relative Receipts Directory Inspection Contract

## Purpose

Before a native directory transaction can rename either receipts directory, it must prove that the directories and every traversed path component are the intended real directories. A path-based `lstat` followed by a later path-based open or rename does not pin the inspected object and leaves a time-of-check/time-of-use gap.

This milestone defines the evidence contract for a future native descriptor-relative inspector. It does not add native inspection methods or perform filesystem operations.

## Required inspection model

1. Native code derives the app-private staging root and canonical profile receipts root from trusted application-owned roots and a validated profile UUID. Dart must not supply arbitrary absolute paths.
2. Open each trusted root as a directory descriptor.
3. Traverse one path component at a time relative to the already-open parent descriptor. Each component must be opened with directory and no-follow semantics.
4. Obtain object identity from `fstat` on the opened descriptor. Do not treat a path-based `stat` or `lstat` result as a pinned identity.
5. Inspect child names relative to the pinned parent descriptor using no-follow semantics. Reject symbolic links, special files, unexpected types, and missing components.
6. Revalidate descriptor identities before returning the report. If the object or parent identity changed, fail closed.
7. Compare filesystem device identity for the canonical receipts directory and selected staging directory. Reject a mismatch or unavailable identity.
8. Keep descriptors alive for the duration of inspection and close every descriptor on every success and failure path.

## Required evidence

The Dart report model distinguishes:
- Entry kind.
- Device and inode identity.
- Parent descriptor identity.
- Whether the entry was opened with no-follow semantics.
- Whether inspection was relative to a pinned parent.
- Whether all components were checked without following links.
- Whether descriptor identity was revalidated.
- Whether the source and destination are on the same filesystem.

A report is verified only when all required evidence is present, all entries are real directories, and filesystem identity matches. The report is read-only and grants no mutation, journal, retry, or deletion capability.

## Platform review observations

### Android

The current Kotlin bridge uses path-oriented helpers such as `File`, `canonicalFile`, `Os.lstat(path)`, `Os.open(path, ...)`, and `Os.link(path, path)`. The reviewed bridge does not currently expose a descriptor-relative `openat`/`fstatat` traversal API for the receipt roots and all intermediate path components. This milestone does not assume an Android API is available without compiling against the project's actual minimum and target SDKs.

### iOS

The current Swift bridge uses URL/path-based `lstat`, `open`, `FileManager.contentsOfDirectory`, and `renamex_np`. `O_NOFOLLOW` on a final path component does not by itself establish no-follow traversal for every parent component. The reviewed bridge does not currently expose a descriptor-relative inspection API for both roots and every path component.

## Native implementation decision

Do not approximate descriptor-relative traversal by repeating path-based checks. Do not add a directory promotion executor until both platform adapters can return the complete evidence defined here.

The native implementation should be separately compiled and reviewed on each platform. If the required primitive is unavailable on a supported OS version, the operation must report unavailable and stop. No fallback to path-based mutation is permitted.

## Verification boundary

- Added a Dart evidence model, contract declaration, and tests.
- Source-contract checks and ZIP integrity checks are run when packaging.
- Dart tests, analyzer/formatter, Kotlin/Swift compilation, Android/iOS builds, and device tests were not run because the relevant SDK/toolchains are unavailable.
- No runtime filesystem race, concurrent mutation, crash, or power-loss testing was performed.
- This milestone is design-only and does not enable receipts installation.
