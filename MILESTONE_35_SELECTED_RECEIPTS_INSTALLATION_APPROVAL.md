# Milestone 35: Selected Receipts Installation Approval

## Purpose

Adds a second, explicit approval boundary after the read-only receipts installation readiness report. The approval is bound to the profile, transaction filename, readiness digest, extracted receipt manifest, and the current six-snapshot native journal head.

## Behavior

- Requires the exact profile-specific phrase `APPROVE SELECTED RECEIPTS INSTALLATION <profileId>`.
- Requires an explicit installation-risk acknowledgement.
- Recomputes the readiness report digest.
- Re-reads the native journal and requires exactly six snapshots.
- Confirms the latest snapshot remains the in-flight `installSelectedReceipts` intent with the expected preservation operations.
- Produces an immutable approval token bound to the latest journal digest and readiness evidence.
- Performs no filesystem writes, canonical directory changes, journal append, database install, rollback, unlock, or artifact deletion.

## Safety boundary

The token authorizes only preparation of a future installer. Every mutation capability remains false. It does not authorize actual receipt installation.

## Verification limitations

The source and focused test files are included. Flutter/Dart SDK execution, formatting, analyzer, Android/iOS builds, native device tests, and power-loss tests were not run in this environment. Native fsync reports remain source-level evidence, not proof of survival under real power loss. The native path-based traversal still has a theoretical TOCTOU race window; this milestone does not eliminate it.
