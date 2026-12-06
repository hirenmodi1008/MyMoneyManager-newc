# Transaction Execution Preflight and Artifact Preservation Verification

This milestone adds a read-only preflight after the user has selected an
authenticated generation and the fresh-authorization coordinator has created
and read back the initial native transaction journal.

## Checks

- Confirms the prepared journal is exactly one initial `prepared` snapshot.
- Binds its profile, marker path, marker digest, and explicit generation choice
  to the user-reviewed preparation report.
- Requires both live and preserved-current database/receipt pairs to have
  passed cryptographic authentication.
- Rejects missing, linked, special, empty, or oversized generation artifacts.
- Computes SHA-256 and byte length for both databases.
- Computes deterministic receipt-tree manifests for both receipt directories.
- Repeats all database and receipt fingerprints after the first scan and
  rejects changes observed during the preflight.
- Confirms the native journal staging directory does not overlap any candidate
  database or receipt path.
- Rechecks the compensation marker digest after journal preparation.

## Safety boundary

The preflight is read-only. It does not preserve/copy files, install a selected
generation, start transaction operations, roll back, unlock a profile, or
delete artifacts. A successful preflight is evidence for a future separately
approved transaction stage, not permission to execute it.

Both candidate generations must be present and authenticated for this
preflight. If either pair is unavailable or fails authentication, preflight
fails closed.

## Validation still required

Python source-contract tests can validate wiring and source invariants, but
Dart/Flutter tests, static analysis, Android/iOS builds, native compilation,
and real-device interruption/power-loss tests are still required.
