# Preserved artifact authentication

This milestone adds a bounded verifier for the two app-private artifacts emitted
by the live-generation preservation executor.

## Verification performed

- Rechecks the staged SQLCipher database and receipt bundle SHA-256 and lengths
  against the preservation receipt.
- Parses the versioned `MMMRCPT1` bundle with bounded entry count, path length,
  per-entry/aggregate size, exact reads, duplicate-path rejection, path traversal
  checks, no-follow filesystem checks, and trailing-byte rejection.
- Extracts receipt files into a new, exclusive, dedicated directory under a
  caller-provided existing temporary parent. Existing extraction directories
  are never overwritten.
- Runs the existing read-only SQLCipher integrity, foreign-key, profile identity,
  and per-attachment AES-GCM receipt authentication against the staged database
  and extracted receipt tree.
- Re-hashes the database, archive, and extracted receipt manifest after crypto
  authentication to detect ordinary concurrent changes.

## Safety boundary

This verifies staged preservation evidence only. It does not install the
selected generation, replace canonical paths, unlock a profile, delete staged
artifacts, or advance the transaction journal. Extracted verification files
are intentionally left in place for review rather than automatically cleaned.

## Validation limits

Python source-contract tests can validate the source contract, but Dart tests,
Flutter analysis, Android/iOS builds, and device crash/power-loss tests remain
pending. No claim of platform-wide atomicity or complete crash safety is made.
