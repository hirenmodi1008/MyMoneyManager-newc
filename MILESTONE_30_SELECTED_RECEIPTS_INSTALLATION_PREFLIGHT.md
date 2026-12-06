# Milestone 30: Selected Receipts Installation Preflight

## Scope
- Adds a read-only preflight for the receipts-only installation path.
- Revalidates the preparation-only authorization digest and exact six-snapshot journal intent.
- Rechecks the private staging directory and both staged files without following symlinks.
- Recomputes SHA-256 and byte length for the selected receipt archive and staged database.
- Parses the `MMMRCPT1` receipt archive framing without extracting files or writing to disk.
- Enforces authenticated entry count and total byte count, bounded paths, no duplicate paths, no traversal/absolute paths, complete payloads, and no trailing bytes.

## Safety boundary
- This milestone performs reads only.
- It does not extract receipts, append a journal record, promote staged files, install receipts/database, replace canonical files, roll back, unlock a profile, or delete artifacts.
- All installation and cleanup capabilities remain false.

## Validation
- Source-contract checks and ZIP integrity checks are performed during packaging.
- Dart/Flutter tests, formatting, analyzer, Android/iOS builds, native device execution, and power-loss tests require a Flutter/Dart environment and supported devices. They are not claimed as passed unless actually run.
