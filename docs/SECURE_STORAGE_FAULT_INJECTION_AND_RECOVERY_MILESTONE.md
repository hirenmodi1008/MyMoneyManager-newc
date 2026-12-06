# Secure Storage Fault Injection & Recovery Milestone

## Scope

This milestone strengthens master-password rotation behavior around journal write and journal deletion failures. It adds deterministic fault-injection test cases to the rotation service test suite.

## Transaction boundary correction

The new credential record is the rotation commit discriminator. Once every profile envelope has been written and the new credential record has been committed, journal deletion is cleanup rather than part of the transaction commit.

Previously, a journal deletion exception entered the rollback branch. A secure-storage implementation can theoretically complete a delete and still report an error. Rolling back after that point could leave old or mixed envelopes without a journal. The service now treats journal deletion failure after commit as a recoverable cleanup condition and does not roll back the committed new-password state. If the journal remains, `recoverPendingRotation()` sees the new credential and rolls forward idempotently.

Failures while writing new envelopes or committing the credential still enter the rollback path. If rollback cannot complete, the journal is retained for recovery.

## Added fault-injection cases

- Journal write fails before persisting: profile envelopes and old credential remain unchanged.
- Journal delete fails before deletion: new credential and new envelopes remain committed; recovery rolls forward and clears the journal.
- Journal delete reports failure after deletion: service does not roll back a committed rotation with no remaining journal.

Existing tests continue to cover envelope-write failures, rollback recovery, credential commit ambiguity, corrupt journals, and incomplete profile sets.

## Verification limits

The test cases are added to source but were not executed because Flutter and Dart SDKs are unavailable in the current environment. Android Keystore and iOS Keychain fault behavior still requires physical-device or platform integration testing.
