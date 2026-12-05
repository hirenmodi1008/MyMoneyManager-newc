# SQLCipher Database File Export/Restore Foundation

## Delivered

- Added closed-session export of the profile's existing SQLCipher database file.
- Export refuses to run while the factory still tracks an open profile handle.
- Export refuses non-empty WAL/SHM/journal sidecars rather than silently
  omitting potentially committed data.
- Export copies to a temporary destination, verifies byte length, then renames.
- Added restore staging that validates the candidate database with the supplied
  256-bit profile key, runs `PRAGMA integrity_check`, and checks the embedded
  `mmm_profile_metadata.profile_id` before replacing the target.
- Existing target database is retained as a rollback file until the staged
  database has passed a second normal factory open/integrity verification.

## Caller contract

1. Stop all writers and close the active profile session cleanly.
2. Export only after close has completed.
3. For restore, ensure no active session exists and provide the correct
   profile-specific database key.
4. Do not restore over an unresolved `.restore-stage` or
   `.restore-rollback` file. Investigate interrupted operations first.

## Important limitations

- This is a SQLCipher database-file primitive, not a complete backup.
- It copies the existing encrypted file byte-for-byte. It does not re-encrypt
  the database under a new key and does not include the registry, receipt key,
  receipt files, or other profile metadata.
- A caller that fails to stop other writers outside this factory can still
  violate the closed-session contract. The application session layer must
  enforce it.
- Export refuses non-empty sidecars. It does not attempt to merge WAL files.
- Flutter SDK unavailable: build, analyzer, and runtime tests were not run.
  ZIP integrity verification is not a compilation test.
