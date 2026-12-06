# Milestone 57: Centralized Flutter Restore Artifact Name Validation

## Implemented

Added `RestoreGeneratedNameValidator` as a shared Dart-only preflight utility.
It validates generated:
- `.stage` filenames;
- `.ready` filenames;
- `.txn.jsonl` transaction journal filenames;
- `_receipts_extracted` directory names.

The validator permits only ASCII letters, digits, underscore, and hyphen in
the generated stem. It rejects empty stems, path separators, traversal strings,
hidden names, unexpected suffixes, Unicode, and over-length values.

Existing caller-specific limits were preserved:
- Native staging bridge call sites: 120-character stem limit.
- File-based Dart staging/journal adapters: 128-character stem limit.
- Extracted receipt directory: 80-character stem limit.

Updated the native bridge wrapper, file staging/journal adapter, and preserved
artifact authenticator to use this common validator instead of repeating
slightly different regular expressions.

The migration inventory now marks
`validateGeneratedRestoreArtifactName` as Flutter implemented. This is a
Dart-side input-validation operation only, not an OS filesystem primitive.

## Safety boundary

This validator does not make a path safe to open by itself. It does not prevent
symlink races, provide descriptor-relative traversal, guarantee atomic
no-replace operations, provide file or directory fsync, or implement
cross-process locks. Existing native filesystem methods remain in place.
No restore transaction capability was enabled or expanded.

## Tests

Added tests for:
- accepted generated names;
- traversal and separator rejection;
- hidden names and invalid suffixes;
- caller-specific length boundaries;
- Unicode and unsupported punctuation rejection.

Flutter tests were authored but not run because Flutter/Dart SDKs are not
available in this environment. Android/iOS builds and device tests were not
run.
