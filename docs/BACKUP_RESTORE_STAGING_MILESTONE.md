# Backup Restore Staging Milestone

## Delivered

- Added `BackupRestoreStager` for an already authenticated/decrypted archive.
- Requires a profile manifest and `profile.db`.
- Validates manifest version, selected Profile ID, and database entry name.
- Writes entries only into a new profile-specific staging directory.
- Validates relative paths remain inside the staging directory.
- Uses `.part` files and verifies staged byte lengths before rename.
- Refuses to overwrite an existing staging directory.
- Cleans up the newly-created staging directory if a write/validation fails.
- Added tests for successful staging, profile mismatch, missing required
  entries, and existing staging directory.

## Caller contract

1. Authenticate and decrypt the outer AES-GCM container first.
2. Decode the payload archive.
3. Build `profile_manifest.json` with `v: 1`, exact `profile_id`, and
   `database_entry: profile.db` before archive encoding.
4. Stage into app-private storage.
5. Validate the staged SQLCipher database with the profile key, verify
   receipt-key and registry envelopes, and check all receipt references.
6. Only then run a separate rollback-capable commit. This class never replaces
   the live database or receipt directory.

## Limitations

- This is staging only, not full restore or atomic commit.
- The staging directory can contain partially written data only during the
  method call; failures trigger cleanup, but process termination may leave it.
  On startup, the app must detect and quarantine/remove abandoned stage folders.
- The caller must ensure the outer container authentication happened before
  invoking this class.
- No Flutter SDK available: analyzer, build, and tests were not run.
