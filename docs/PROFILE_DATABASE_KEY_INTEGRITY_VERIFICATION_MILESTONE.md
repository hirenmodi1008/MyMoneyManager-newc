# Profile Database Key Integrity Verification Milestone

## Scope

This milestone hardens the existing read-only profile database verification flow. It does not create, migrate, rewrite, or delete profile databases or key envelopes.

## Changes

- The envelope service now exposes optional envelope inventory when its backing store implements `ProfileKeyEnvelopeInventory`.
- The database verifier compares inventory IDs with registered profile IDs and reports envelopes without a matching registry entry as `orphanedEnvelope`.
- Orphaned envelopes are reported without attempting to open, alter, or delete them. The report explicitly warns that they were left untouched.
- The verifier clears its temporary unwrapped database-key byte list in a `finally` block after the database open attempt and verification flow.
- The verification screen displays an Orphaned keys count and a distinct status label.
- Tests cover orphan envelope reporting and best-effort clearing of the verifier's temporary key buffer.

## Important behavior

- A registered profile is `verified` only when its envelope can be unwrapped, the SQLCipher database opens, profile ownership matches, integrity verification succeeds, and the database handle closes successfully.
- A missing envelope is reported separately from a general verification failure.
- A wrapped key without a registry record is reported as an orphan. This does not prove that the corresponding database file exists or is recoverable.
- If a custom envelope store does not implement `ProfileKeyEnvelopeInventory`, orphan detection is unavailable for that store.
- Zeroing the Dart byte list is best-effort memory hygiene. It cannot guarantee that cryptographic libraries, platform channels, or the SQLCipher plugin did not make internal copies.

## Validation status

- ZIP archive integrity is checked when packaging.
- Flutter tests and Dart analysis must be run in a Flutter/Dart SDK environment.
- Android Keystore, iOS Keychain, and real SQLCipher database verification still require device/integration testing.
