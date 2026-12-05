# Recovery Marker Absolute Path Boundary Milestone

## Changes
- Durable recovery marker paths are normalized as absolute paths before containment checks.
- Journal and preserved database paths must already be absolute and remain lexically inside the configured staging root.
- Preserved receipt paths must be absolute and match the expected profile-specific receipt sibling location.
- Added regression tests rejecting relative journal and database paths.

## Safety boundary
These are lexical path checks. They do not eliminate symlink races or filesystem time-of-check/time-of-use races; callers must still hold the profile maintenance lock and restrict filesystem write access during recovery.

## Validation status
ZIP integrity was checked. Flutter format, analyzer, build, and tests were not run because the Flutter SDK is unavailable.
