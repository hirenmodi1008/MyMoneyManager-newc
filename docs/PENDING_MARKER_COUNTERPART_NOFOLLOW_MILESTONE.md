# Pending Marker Counterpart No-Follow Milestone

## Changes
- Durable counterpart detection for a `.json.pending` marker now uses `FileSystemEntity.type(..., followLinks: false)`.
- Only a regular file at the durable `.json` path counts as an existing counterpart.
- A symbolic link at that path is no longer followed or counted as a durable marker.
- Added a test for a pending marker paired with a symlink at its durable counterpart path. The test skips where symlink creation is unavailable.

## Security boundary
- This check determines file type without following a link; it does not authenticate the durable marker's contents or prevent concurrent filesystem replacement.
- Pending markers remain manual-review items and are never promoted, overwritten, or deleted by this scanner.

## Validation status
- ZIP archive integrity checked.
- Flutter formatter, analyzer, unit tests, builds, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
