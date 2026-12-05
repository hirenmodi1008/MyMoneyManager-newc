# Profile Migration Manager Milestone

## Included

- Inspects every profile (including archived profiles by default) and reports whether it has a legacy key, an encrypted key envelope, both, or neither.
- Runs key migration sequentially through `ProfileKeyMigrator`.
- Emits per-profile progress callbacks suitable for a progress UI.
- Isolates failures: one profile's failure does not stop later profiles.
- Reports migrated, already migrated, failed, and no-key-found counts.
- Does not rewrite SQLCipher database files or delete data. The existing migrator deletes a legacy key only after decrypting the new envelope and comparing the key bytes.

## Important limitations

- This is a coordination service, not yet connected to app startup or the Profiles UI.
- The `noKeyFound` status is reported for review. It does not create a new key because doing so could make an existing database inaccessible.
- `envelopeOnly` is treated as already migrated. It does not independently open the database to validate the SQLCipher key.
- Build and tests have not been run in this environment; the Flutter SDK is unavailable.
