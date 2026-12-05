# Milestone 37: Selected Receipts Installation Transaction Design

## Purpose

Creates a deterministic, immutable design artifact from the verified Milestone 36 executor preflight. It defines the future directory transaction and crash-recovery boundaries without executing any operation.

## Ordered transaction design

1. Revalidate the approved preflight evidence.
2. Acquire an exclusive native transaction lock and hold it throughout the operation.
3. Verify the canonical destination, entry types, and same-filesystem constraints.
4. Preserve the current canonical receipts directory using an atomic no-replace directory rename.
5. Promote the extracted selected receipts directory using an atomic no-replace directory rename.
6. Fsync every affected parent directory.
7. Re-read the canonical receipts tree and verify its manifest.
8. Only after successful verification, complete the in-flight receipts journal operation.

## Interruption and recovery policy

- If only the original directory remains preserved, recovery must inspect both generated names and current journal state before any future action.
- If both original and selected directories exist, require manual review.
- If only the selected directory exists, require manual review.
- If neither exists, require manual review.
- Any symlink, special entry, unexpected name, partial state, or unavailable inspection requires manual review.
- Never automatically retry a rename or delete either side based on an ambiguous inspection result.

## Native adapter gap

The current native adapter exposes no-replace promotion for generated regular files in the private staging directory. It does not expose descriptor-relative, no-follow directory renames between the extracted staging tree and the canonical profile receipts directory. It also does not expose a native transaction lock spanning that complete directory operation. Therefore this design explicitly reports that the current adapter cannot execute directory promotion.

A future implementation must provide descriptor-relative no-follow inspection, same-filesystem validation, exclusive transaction locking, atomic no-replace directory rename operations, durable parent-directory fsync, and read-only interrupted-operation inspection on both Android and iOS. Cross-filesystem rename must fail closed; no copy-and-delete fallback is permitted in the critical promotion path.

## Safety boundary

This milestone is design-only. It does not install or replace receipts, modify the database, append the journal, roll back, unlock the profile, or delete artifacts. All execution and mutation capability flags remain false.

## Verification limitations

Source-contract checks and ZIP integrity checks were performed. Flutter/Dart tests, formatter, analyzer, Android/iOS builds, native device tests, and power-loss tests were not run in this environment. The design does not claim runtime or power-loss correctness.
