# Backup Read-Only Cryptographic Verification Milestone

## Scope

Extended the user-facing `.mmbak` inspection flow from outer-container and archive checks to read-only verification of the staged SQLCipher database and encrypted receipt attachments.

## Verification sequence

1. Select a `.mmbak` file for the currently open profile.
2. Enter the backup password and verify the app master password.
3. Authenticate/decrypt the password-protected backup and decode its archive.
4. Confirm the profile manifest and required key/recovery entries.
5. Confirm the archived database-key envelope exactly matches the installed envelope for the selected profile. This milestone intentionally does not import or overwrite profile key envelopes.
6. Unwrap the installed database key in memory and decrypt the portable receipt-key envelope in memory. The new receipt-envelope helper does not persist the key.
7. Stage the database and receipt files in the app temporary directory.
8. Run `BackupRestoreIntegrityVerifier`: SQLCipher `integrity_check`, `foreign_key_check`, profile metadata ownership, table row counts, and AES-GCM authentication of every database-referenced receipt.
9. Clear transient key buffers and delete staging files.

## Safety boundary

This remains a verification-only workflow. It does not replace the live database, receipts, database-key envelope, receipt-key storage, or registry recovery envelope. The archived database-key envelope must match the installed envelope, so this flow currently validates a backup for the already configured profile on the same installation. Cross-device or new-install restoration is not implemented here.

## Tests added

- Portable receipt-key envelope decrypts to the expected 32-byte key without persisting it.
- Portable receipt-key envelope bound to another profile is rejected.
- Existing SQLCipher integrity verifier test still checks invalid key sizes before attempting native database open.

## Validation limits

Flutter and Dart SDKs are not available in the build environment. The Dart tests, formatter, analyzer, Android build, and iOS build have not been run. Static source assertions and ZIP integrity validation are reported separately in the delivery response.
