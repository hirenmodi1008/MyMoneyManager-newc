# Backup Restore Crash Recovery Inspection Milestone

## Added
- Read-only startup scanner for `restore_commit_<profileId>.json` journals.
- Strict journal version, required-field, phase, filename/profile-ID and rollback-path validation.
- Checks whether the previous database rollback copy, receipt rollback directory, live receipt directory and profile database exist.
- Returns a structured recovery status and human-readable evidence summary.
- Invalid journals are surfaced as untrusted and are never acted on automatically.

## Safety decision
This milestone intentionally does not auto-rollback or auto-finalize. The journal is not sufficient proof that the live database and receipt directory belong to the same generation, especially if the process died between a filesystem rename and the next journal write. Automatically choosing one side could destroy valid financial records or receipts.

## Startup integration contract
- Run inspection before opening any profile database or allowing profile writes.
- If any item is `journalNeedsManualRecovery` or `journalInvalid`, keep that profile locked and present a recovery workflow.
- Preserve all journal and rollback artifacts until a recovery operation has verified the selected database with its SQLCipher key and verified receipt authentication with the receipt key.
- A future milestone must implement explicit rollback/finalize actions, including journal state transitions and post-recovery integrity verification.

## Limitations
- Read-only inspection only. No recovery mutations are performed.
- Does not resolve the interrupted state.
- Does not authenticate the journal itself; journal values are validated structurally and against expected paths.
- Build, analyzer, unit tests and device tests were not run because Flutter SDK is unavailable in this environment.
