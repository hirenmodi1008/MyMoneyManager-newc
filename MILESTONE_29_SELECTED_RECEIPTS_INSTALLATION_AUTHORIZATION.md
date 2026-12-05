# Milestone 29: Selected Receipts Installation Authorization

## Scope
- Adds a profile-bound authorization gate for the next receipts-only installation stage.
- Requires a verified six-snapshot journal append reconciliation, the exact in-flight `installSelectedReceipts` intent, matching evidence binding, and fresh explicit typed confirmation.
- Rechecks staged database and receipt archive file types, lengths, SHA-256 hashes, and staging isolation immediately before issuing authorization.
- Issues an immutable, digest-bound authorization tied to the profile, transaction, journal head, evidence binding, final integrity evidence, and staged artifact fingerprints.

## Safety boundary
- This is authorization for a future receipts-step preparation only.
- It does not install receipts, create a transaction step, append another journal record, replace canonical files, install the database, roll back, unlock the profile, or delete artifacts.
- All actual installation and cleanup capabilities remain false.

## Validation
- Source-contract checks and ZIP integrity checks are performed during packaging.
- Dart/Flutter tests, formatting, analyzer, Android/iOS builds, native device execution, and power-loss testing require a Flutter/Dart environment and supported devices. They are not claimed as passed unless actually run.
