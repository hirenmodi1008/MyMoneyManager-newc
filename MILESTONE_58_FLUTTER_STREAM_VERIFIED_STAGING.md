# Milestone 58: Flutter Stream-Verified Staged File Copy

## Implemented in Dart

Improved `VerifiedFileStagingAdapter` so it opens the source file once and
computes SHA-256 over the exact byte chunks written to the exclusive `.stage`
destination.

The copy now:
1. Performs the existing no-follow path-type checks for source and destination
   directory.
2. Opens the source once as a `RandomAccessFile`.
3. Checks the opened source length against the authenticated expected length.
4. Streams 64 KiB chunks from that same open handle into a newly created
   exclusive staging file.
5. Hashes those exact chunks while copying.
6. Rejects growth beyond the expected length and rejects short copies.
7. Flushes and closes the staged output.
8. Checks the copied stream digest against the expected SHA-256.
9. Re-reads the staged path and verifies its final length and digest before
   returning the staged artifact.

This avoids the previous sequence where the source was hashed through one
path read and copied through a separate `openRead()` path read. It narrows the
possibility of the source changing between verification and copy.

Added a Flutter unit test for a zero-byte source with the correct SHA-256.
Existing successful copy, digest mismatch, and destination-collision tests
remain in place.

## Important limits

This is a safer Dart copy implementation, not a complete native filesystem
replacement:
- Dart does not expose portable `O_NOFOLLOW` or descriptor-relative opens
  through this adapter. The path type check and later open still have a
  theoretical time-of-check/time-of-use race.
- `RandomAccessFile.flush()` is not a portable promise of file `fsync` plus
  parent-directory `fsync`.
- This operation does not perform atomic no-replace promotion to a canonical
  destination.
- It does not implement a cross-process profile transaction lock.
- A partial staged file is deliberately preserved as evidence if copying
  fails; it is not promoted or deleted automatically.

The migration inventory marks only `copyAndHashVerifiedStagedFile` as Flutter
implemented. Native durability sync, no-follow traversal, promotion, journal,
and transaction-lock capabilities remain pending. No receipts directory
transaction was enabled.

## Verification

- Static source checks confirm the copy hashes the same chunks it writes,
  enforces exact byte count, and keeps the transaction capability disabled.
- Flutter unit tests were updated but not executed because Flutter/Dart SDKs
  are unavailable in this environment.
- Android/iOS builds and device tests were not run.
