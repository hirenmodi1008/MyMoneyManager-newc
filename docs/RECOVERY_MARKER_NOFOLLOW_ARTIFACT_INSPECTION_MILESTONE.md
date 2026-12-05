# Recovery Marker No-Follow Artifact Inspection Milestone

## Changes
- Durable marker reconciliation now checks restore journal, preserved database, and preserved receipt directory using filesystem entity types with `followLinks: false`.
- A symlink cannot satisfy the presence check for a preserved database or receipt directory.
- A symlink cannot be treated as a regular restore journal.
- Missing or wrong-type preserved artifacts produce `artifactsChanged`; a cleanup-completed marker with any journal entry remains invalid.
- Added a regression test showing a symlink to an unrelated database does not satisfy the preserved database check.

## Safety boundary
This narrows symlink-following during inspection. It does not eliminate time-of-check/time-of-use races, prove file contents, or replace cryptographic authentication of the live database and receipts.

## Validation status
ZIP integrity is checked. Flutter formatting, analyzer, build, and tests were not run because the Flutter SDK is unavailable in this environment.
