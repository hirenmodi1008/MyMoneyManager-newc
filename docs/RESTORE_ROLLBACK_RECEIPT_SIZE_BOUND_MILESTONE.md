# Restore Rollback Receipt Size Bound Milestone

## Production hardening

The rollback authenticator now enforces the same attachment size limit as
receipt creation: 15 MiB plaintext plus 12 bytes of AES-GCM nonce and 16 bytes
of authentication tag (15 MiB + 28 bytes total).

Before reading a receipt, it checks the advertised file length. It then reads
through a file handle with a strict maximum of one byte above the allowed
limit, closes the handle, and rejects a length mismatch or oversized read.
This prevents a malformed, unexpectedly large receipt from causing an
unbounded `readAsBytes()` allocation during rollback authentication.

The existing AES-GCM authentication and zeroing of the payload buffer remain
in place.

## Regression coverage

Added a Dart source-contract test and Python tooling test for the size limit,
bounded file read, and file-length consistency check.

## Validation limits

The file length check and subsequent bounded read are not an atomic snapshot.
The bounded read limits memory use even if the file grows after the length
check, but the portable Dart API does not prevent concurrent replacement.
Flutter/Dart execution and Android/iOS testing remain required.
