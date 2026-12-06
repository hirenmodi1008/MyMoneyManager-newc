# Backup Restore Receipt Path Boundary Testing

## Scope

This milestone extracts the existing staged-receipt relative-path guard into a directly testable validation function. The verifier continues to apply the same guard before resolving a database-recorded receipt path beneath the staging directory. No backup format, database schema, or restore commit behavior changes.

## Coverage added

- Accepts a normal nested relative receipt path.
- Rejects empty paths.
- Rejects parent-directory traversal at the beginning and within nested paths.
- Rejects absolute paths, including Windows drive-style paths.
- Rejects backslash separators, empty path segments, and dot segments.

## Safety boundary

The validator prevents lexical path traversal. It does not independently prove filesystem containment in the presence of malicious symlinks inside a staging directory. The restore staging workflow must continue to create and protect its staging tree using the existing no-follow and exclusive staging safeguards.

## Verification status

The validation function is used by `BackupRestoreIntegrityVerifier` for each attachment reference. Focused unit tests have been added. Flutter/Dart SDK was unavailable, so tests, analyzer, formatter, and Android/iOS builds were not executed.
