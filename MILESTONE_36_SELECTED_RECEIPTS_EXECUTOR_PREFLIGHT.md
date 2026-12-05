# Milestone 36: Selected Receipts Executor Preflight

## Purpose

Adds the final read-only preflight before any future selected-receipts installer could be implemented. It consumes the explicit approval from Milestone 35, the readiness report, the transaction preparation, the immutable installation plan, and the native journal store.

## Checks

- Confirms approval, readiness, preparation, plan, profile, and transaction filename are mutually bound.
- Recomputes preparation, readiness, and approval digests.
- Rechecks the staged archive length and SHA-256.
- Rechecks the extracted receipts manifest, file count, total bytes, and SHA-256.
- Rejects symlinks and special filesystem entries and enforces the existing 10,000-file / 2 GiB limits.
- Confirms the extracted tree and archive remain under the private staging root and are isolated from the canonical receipts destination.
- Re-reads the native journal and requires the exact six-snapshot boundary and the expected in-flight `installSelectedReceipts` operation.
- Produces an immutable preflight evidence report.

## Safety boundary

This milestone does not create, replace, rename, or delete any file. It does not append the journal, install receipts or database, roll back, or unlock the profile. All mutation capability flags remain false. The report is evidence for a future separately implemented installer, not permission to execute one.

## Verification limitations

Source-contract checks and ZIP integrity checks were performed. Flutter/Dart tests, formatting, analyzer, Android/iOS builds, native device tests, and power-loss tests were not run because the SDK/runtime is unavailable here. Native path-based traversal still has a theoretical TOCTOU window; this milestone does not claim race-free filesystem operations or actual power-loss guarantees.
