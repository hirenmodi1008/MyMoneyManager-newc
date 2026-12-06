# Verified live generation preservation executor

This milestone implements the first two journaled preservation operations.

## What it does

- Requires a phase-two authorization whose plan digest matches the immutable
  preservation plan.
- Requires a callback confirming the profile database session is closed.
- Rechecks the live database and receipt-tree fingerprints before copying.
- Copies the live SQLCipher database to an exclusive staging file, promotes it
  to a unique no-replace native staging name, and verifies its SHA-256 and size.
- Packs the receipt tree into a single versioned `MMMRCPT1` archive. Each entry
  records a UTF-8 relative path, byte length, and file bytes. Symlinks and
  special files are rejected. The archive is promoted no-replace and hashed.
- Persists write-ahead journal intent and completion for the two preservation
  operations.
- Rechecks that the database session remains closed and that the live source
  fingerprints did not change.

## What it does not do

It does not install the selected generation, replace canonical database or
receipt paths, unlock the profile, delete any artifacts, or automatically
retry an interrupted operation. Any failure leaves the journal and staged
artifacts for manual review.

## Integration and validation limits

This executor is a core service and is not wired to a production UI action.
Callers must supply a trustworthy session-closed check and a fresh fingerprint
callback. Android's staging promotion is no-replace hard-link/unlink rather
than atomic rename; iOS uses exclusive rename. Neither platform has been built
or power-loss tested in this environment. Dart/Flutter tests remain pending.
