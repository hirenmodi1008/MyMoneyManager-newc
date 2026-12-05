# Milestone 27: Selected Generation Journal Append Executor

## Scope
- Adds a one-shot executor for the already-authorized `installSelectedReceipts` write-ahead journal intent.
- Revalidates the authorization digest, exact journal head, preservation history, and proposed intent before writing.
- Uses the native durable journal store's compare-and-append operation.
- Reads back the complete journal and requires exactly six snapshots with the expected in-flight intent.
- Treats any append error or read-back ambiguity as `appendOutcomeUncertain`; it never retries automatically.

## Safety boundary
- This milestone appends only the journal intent.
- It does not install receipts or a database, replace canonical files, run a transaction step, roll back, unlock a profile, or delete artifacts.
- Canonical database and receipt paths are not opened or mutated by this executor.
- A verified append leaves the journal at `liveReceiptsPreserved` with `installSelectedReceipts` in flight. Manual recovery remains required if the native result is uncertain.

## Validation
- Source-level checks and ZIP integrity checks are performed when packaging.
- Dart/Flutter tests, formatting, analysis, Android/iOS builds, native device execution, and power-loss testing require a Flutter/Dart environment and supported devices. They must not be treated as passed unless run there.
