# Backup Export / Restore Round-Trip Completeness Milestone

## Scope

Added composition-level tests for the existing `BackupPayloadArchive`, `PasswordProtectedBackupService`, and `BackupRestoreStager`. The tests assemble a representative caller-supplied entry set, encode it, protect it with the password-based backup envelope, authenticate and open it, then stage the decoded archive.

This is a round-trip contract test for supplied entries. It does not add a production exporter that discovers the live SQLCipher database, receipt directory, or key envelopes automatically.

## Coverage added

- Round-trips a profile manifest, database bytes, encrypted receipt bytes, receipt-key envelope bytes, and recovery-envelope bytes through the password-protected archive workflow.
- Verifies every supplied entry exists after staging and is byte-for-byte identical.
- Compares the complete staged file set with the supplied entry-name set, detecting omitted or unexpected files.
- Confirms wrong passwords fail before a staging directory is created.
- Confirms profile substitution fails before a staging directory is created.
- Confirms an authenticated but malformed archive is rejected before staging creates a directory.

## Important completeness boundary

The test proves completeness only relative to the explicit input map supplied by the test. It does not prove that a future production export coordinator collected every file from a real profile. The existing payload assembly documentation still assigns live database export, receipt enumeration, profile scoping, and key/recovery-envelope collection to an application orchestration layer.

The staged database bytes in this composition test are fixtures, not a native SQLCipher database. Real SQLCipher integrity and attachment verification remain covered by the separate integrity-verifier path and still require device/runtime validation.

## Verification status

Static source checks and ZIP integrity checks were run. Flutter/Dart SDK was unavailable, so Flutter tests, analyzer, formatter, Android build, and iOS build were not executed.
