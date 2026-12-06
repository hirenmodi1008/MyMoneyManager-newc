# Milestone 31: Selected Receipts Installation Transaction Preparation

## Scope
- Re-runs the complete Milestone 30 read-only preflight immediately before preparing the next operation.
- Produces an immutable, deterministic envelope for the future receipts installation operation.
- Binds the selected profile, transaction, transaction plan, authorization, journal intent, archive fingerprint, archive format/inventory, staging directory, and intended canonical receipt directory.
- Confirms that the staged archive is isolated from the canonical receipt destination.

## Safety boundary
- This milestone creates only an in-memory preparation artifact.
- It does not extract receipt files, create the destination directory, replace the canonical receipt directory, append a journal record, install the database, roll back, unlock the profile, or delete artifacts.
- Every mutation capability remains false.

## Validation
- Source-contract checks and ZIP integrity checks are run during packaging.
- Dart/Flutter tests, formatter, analyzer, Android/iOS builds, native device execution, and power-loss tests are not claimed as passed without the required SDK and devices.
