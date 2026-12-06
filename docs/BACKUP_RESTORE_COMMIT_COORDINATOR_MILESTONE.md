# Backup Restore Commit Coordinator Milestone

## Added
- `BackupRestoreCommitCoordinator` accepts only a matching integrity report.
- Requires the SQLCipher database key and the matching profile ID.
- Exports the existing closed SQLCipher database as a rollback copy before replacement.
- Preserves the old receipt directory, installs staged encrypted receipts, then restores the staged SQLCipher database.
- Writes a durable phase journal in the staging directory.
- On failures caught by the running process, attempts to restore the prior receipt directory and prior database.
- Rejects symbolic links while copying receipt files and verifies copied file lengths.

## Required caller contract
1. Stop background jobs and all profile writers.
2. Close the profile database session.
3. Authenticate/decrypt the outer backup container.
4. Stage the payload and run `BackupRestoreIntegrityVerifier`.
5. Call `commit` with that exact report and the selected profile's database key.
6. Re-open the profile only after commit returns successfully.

## Important limitations
- This is not an atomic multi-resource transaction. A process kill, OS crash, or power loss between database and receipt-directory operations can leave the journal and rollback artifacts. The app must inspect the journal on next launch and provide a recovery flow before opening that profile.
- Automatic crash recovery is not implemented in this milestone. Never delete a journal or rollback artifact just because it is old.
- The receipt key is not installed by this coordinator. It must already be available and verified before restore verification/commit.
- The coordinator does not update encrypted profile registry metadata or recovery envelopes.
- It does not replace profile-level maintenance locks; caller must prevent concurrent access.
- Build, analyzer, unit tests, and device tests were not run because Flutter SDK is unavailable in this environment.
