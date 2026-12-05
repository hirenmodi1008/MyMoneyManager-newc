# Milestone 33: Extracted Receipts Native Durability Verification

## Scope
- Adds Android and iOS native operations to flush every regular file in an extracted receipt tree, then each directory bottom-up, and finally the private staging parent directory.
- Native code uses `lstat` and no-follow opens; symlinks and special entries are rejected.
- Native traversal is bounded to 10,000 files and 2 GiB.
- Adds a Dart verifier that checks the extraction evidence digest, re-hashes the complete tree before and after native sync, and compares native file count and byte totals with the authenticated manifest.
- Produces an immutable durability evidence report.

## Safety boundary
- Native syncing is a durability operation on the isolated staging tree only.
- No canonical receipt directory is created or replaced; no journal append or database install occurs.
- Rollback, unlock, and artifact cleanup remain unavailable.
- Source-level changes are not proof of runtime durability. Actual Android/iOS execution and power-loss testing are still required.

## Validation
- Source-contract checks and ZIP integrity checks are performed during packaging.
- Dart/Flutter tests, formatter, analyzer, Android/iOS builds, native device tests, and power-loss tests are not claimed as passed unless actually run.
