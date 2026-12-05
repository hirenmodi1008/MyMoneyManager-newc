# Explicit Restore Rollback Executor Milestone

## Added
- A rollback executor that requires an explicit confirmation flag.
- Requires a matching, fully authenticated previous-generation report.
- Re-checks that key recovery artifacts and the current file-presence state have not changed since inspection.
- Preserves the current database and receipt directory before applying the previous generation.
- Restores the previous receipt directory and SQLCipher database.
- Performs a second cryptographic authentication pass against the newly live previous generation.
- Writes a separate recovery marker and retains the original journal and all rollback artifacts.

## Required caller contract
- Keep the profile locked and stop every writer/background task.
- Close all database handles before invoking.
- Obtain keys only through the established profile authentication workflow.
- Run `BackupRestoreCrashRecovery.inspect` and `RestoreRollbackCryptoAuthenticator.authenticate` immediately before invoking.
- Show the consequences and obtain explicit user confirmation.
- Do not reopen the profile until this method returns successfully and the caller reconciles the recovery marker.

## Safety and limitations
- This is a best-effort multi-file operation, not a crash-atomic transaction.
- A process kill between receipt and database replacement can still require manual recovery. The current database and receipt copies are retained for that reason.
- If there was no prior database before the failed restore, this executor refuses the rollback path; that case needs a separate "return to empty profile" recovery flow.
- It does not delete the original restore journal, displaced current-generation files, or previous-generation source artifacts.
- Recovery marker reconciliation and journal completion handling are a follow-up.
- Build, analyzer, unit tests and device tests were not run because Flutter SDK is unavailable.
