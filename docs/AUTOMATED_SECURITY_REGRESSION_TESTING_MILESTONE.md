# Automated Security Regression Testing Milestone

## Added regression coverage

The profile database key verifier test suite now covers:

1. A valid envelope opens the matching profile database, verifies integrity, closes the handle, and clears the verifier-owned transient key buffer.
2. A registered profile with no envelope is reported as `missingEnvelope` without opening a database.
3. An envelope with malformed data is reported as failed without opening a database.
4. Copying an envelope to another profile ID fails authentication because profile ID is bound as AES-GCM associated data.
5. A SQLCipher open failure is reported and the transient key buffer is cleared.
6. An integrity-check failure is reported and the opened database handle is closed.
7. A handle claiming a different profile owner is rejected and closed.
8. A database close failure prevents the result from being reported as verified.
9. An envelope without a registry record is reported as `orphanedEnvelope` and is left untouched.
10. Archived profiles are excluded when `includeArchived` is false.
11. An incorrect master password aborts verification before any database is opened.

The master password rotation tests also retain fault-injection coverage for journal writes, envelope writes, credential commits, journal deletion, and recovery.

## Correctness fix found while adding tests

`ProfileKeyEnvelopeService.unwrapDatabaseKey` returns an immutable list. The verifier previously attempted to zero that returned list directly in its `finally` block. It now makes a mutable transient copy, passes that copy to the database factory, and clears the verifier-owned copy in `finally`.

This is best-effort Dart-side cleanup only. Native database code or cryptographic libraries may create their own internal copies.

## Scope and safety

- Verification is read-only: it does not create, migrate, rewrite, or delete profile databases or key envelopes.
- Orphaned key envelopes are reported, not modified.
- A successful fake database test does not prove behavior of the real SQLCipher plugin or platform secure storage.
- Production validation still requires running the Flutter test suite, Dart analysis/formatting, Android and iOS integration tests, and physical-device checks.

## Validation status for this package

The archive is checked for ZIP integrity. The environment used to prepare this milestone does not have Flutter or Dart SDK installed, so the Dart tests and analyzer have not been executed here.
