# Restore Rollback Cryptographic Authentication Milestone

## Added
- Read-only SQLCipher open of the preserved previous-generation database.
- SQLCipher `PRAGMA integrity_check` and `foreign_key_check`.
- Embedded profile ID verification to prevent cross-profile restore.
- Row counts for core finance tables.
- Reads every attachment reference from the rollback database.
- Validates each receipt relative path, rejects duplicate references and missing/truncated files.
- AES-256-GCM authentication of each encrypted receipt using the supplied profile receipt key and AAD `profileId|transactionId`.
- Best-effort zeroing of decrypted receipt bytes and encrypted payload buffers after authentication.

## Output
`RestoreRollbackAuthenticationReport.fullyAuthenticated` is true only when SQLCipher integrity, foreign-key checks and all referenced receipt authentication checks pass.

## Safety boundary
- This component is read-only. It does not replace the live database or receipt directory.
- It authenticates only receipts referenced by `transaction_attachments`; unreferenced files are not adopted into the restored profile.
- It does not prove the journal itself is authentic.
- It does not update registry metadata, master credentials or recovery envelopes.
- Dart memory zeroing is best effort and cannot guarantee all runtime/native copies are erased.
- Caller must source the exact validated rollback paths from `BackupRestoreCrashRecovery.inspect`, keep the profile locked, and obtain the correct keys through the existing authentication workflow.
- Do not call the commit/restore operation unless this report is fully authenticated and a separate explicit user confirmation has been recorded.

## Validation
- ZIP integrity checked.
- Flutter build, analyzer, unit tests and device tests were not run because Flutter SDK is unavailable in this environment.
