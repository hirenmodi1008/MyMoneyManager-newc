# Native Durable Journal Preparation Milestone

This milestone adds `NativeDurableJournalPreparationService`, a production composition layer for the native durable journal adapter.

The service requires a fresh, profile-bound `FreshRecoveryAuthorization`, verifies native bridge, file-fsync, directory-fsync, and exclusive-lock capability flags, confirms the native private staging directory is available, creates the initial transaction journal exclusively, then reads it back and requires an exact one-snapshot match.

The service does not execute transaction operations, replace canonical database or receipt files, unlock a profile, or delete artifacts. A failed or uncertain create/read-back is preserved for manual review. Journal persistence alone is not rollback readiness and does not grant execution approval.

The rollback readiness verifier intentionally continues to report `journalDurablyPersisted: false` until the live recovery UI and transaction lifecycle persist and bind a journal to a specific approved recovery attempt. Flutter/Dart and native platform builds must still be run on supported toolchains, followed by device-level crash/power-loss testing.
