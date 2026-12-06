# Backup Restore Integrity Verification Milestone

## Delivered

- Added read-only verification for a staged SQLCipher database.
- Validates 256-bit database and receipt keys before opening.
- Runs SQLCipher `PRAGMA integrity_check` and `PRAGMA foreign_key_check`.
- Confirms embedded `mmm_profile_metadata.profile_id` matches the selected
  profile.
- Counts key finance tables for a post-restore comparison report.
- Verifies every database attachment reference points to an existing staged
  encrypted receipt file.
- Authenticates/decrypts each receipt using AES-256-GCM with the established
  profile/transaction AAD, then clears the plaintext buffer best-effort.
- Returns table counts and attachment verification counts.

## Required backup layout

The staged directory must contain `profile.db` and each receipt file at the
exact relative path recorded in `transaction_attachments.encrypted_relative_path`.
The database and receipt keys must be obtained from their authenticated key
envelopes before calling the verifier.

## Limitations

- The verifier does not commit or replace live data.
- It does not validate the encrypted registry recovery envelope or master
  credential envelope.
- It assumes the SQLCipher schema includes all listed tables and the metadata
  table.
- The minimal test covers early key-size rejection only. Device-level SQLCipher
  and receipt decryption tests remain required.
- Flutter SDK unavailable: analyzer, build, and tests were not run.
