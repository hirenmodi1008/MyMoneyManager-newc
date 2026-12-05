# Post-Restore Live Authentication Milestone

## Scope

The restore commit coordinator now performs a second, read-only cryptographic verification against the installed profile generation before deleting its rollback database copy, rollback receipt directory, or commit journal.

## Commit sequence

1. Preserve the current encrypted database and receipt directory.
2. Install the staged receipt generation.
3. Install the staged SQLCipher database through `SqlCipherProfileDatabaseFactory.restoreEncryptedDatabase`, which independently checks the database key, SQL integrity, and profile metadata.
4. Authenticate the installed database using the profile database key and run SQL integrity and foreign-key checks.
5. Authenticate every receipt referenced by the installed database using the receipt key and profile/transaction AAD.
6. Compare installed table counts and attachment count with the pre-commit `BackupRestoreIntegrityReport`.
7. Delete rollback artifacts and journal only after all live checks pass.

If live authentication or count comparison fails, the coordinator enters its rollback path and restores the prior receipt directory and encrypted database where available.

## Tests added

- Successful commit verifies that live authentication occurs before rollback artifacts are removed.
- Failed live authentication restores the previous database and receipt directory.

These tests use fake filesystem/database factory and authenticator implementations. They do not prove native SQLCipher behavior or device-level crash recovery.

## Limitations

- Flutter/Dart SDK was unavailable in the authoring environment, so tests and analyzer were not executed.
- This milestone does not implement portable database-key envelope import, receipt-key envelope import, or registry recovery envelope restoration for a different device/profile.
- Startup crash recovery remains a separate explicit-recovery workflow; this change covers errors observed during the running commit operation.
