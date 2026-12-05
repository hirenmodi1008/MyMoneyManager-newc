# Backup Restore Attachment Integrity & Missing File Detection

## Scope

This milestone extracts the per-receipt staged-file verification from the SQLCipher verifier into a focused asynchronous helper. The production verifier calls this helper for every row in `transaction_attachments`. The helper checks the recorded relative path, confirms the file exists, rejects truncated envelopes, and authenticates the encrypted bytes with AES-256-GCM using the expected profile/transaction associated data.

No database schema, backup archive format, or restore commit behavior changes.

## Automated test coverage added

- Valid encrypted receipt is accepted.
- Missing referenced receipt is rejected.
- Truncated encrypted envelope is rejected.
- Modified authentication tag is rejected.
- Wrong receipt key is rejected.
- Receipt authenticated for another transaction is rejected.
- Receipt authenticated for another profile is rejected.
- Invalid receipt-key length is rejected.
- Unsafe relative path is rejected before file access.

## Security and correctness boundaries

- The helper decrypts only to verify authentication and clears the returned plaintext buffer immediately on a best-effort basis.
- The helper validates lexical relative paths. It does not independently defend against a malicious symlink planted inside the staging tree; existing no-follow staging protections remain required.
- These focused tests exercise the AES-GCM envelope and filesystem checks using temporary files. They do not open a real SQLCipher database, prove the entire backup export/import path, or simulate operating-system crashes.
- Existing `BackupRestoreIntegrityVerifier` remains responsible for SQLCipher integrity, foreign-key checks, profile metadata, and iterating the database attachment rows.

## Verification status

Static source checks and ZIP integrity checks were run. Flutter/Dart SDK was unavailable, so Flutter tests, analyzer, formatter, Android build, and iOS build were not executed.
