# Recovery Staging Root No-Follow Validation Milestone

## Changes
- Recovery inspection checks the staging root's filesystem entity type with `followLinks: false` before listing it.
- A missing staging root still returns an empty result.
- A regular directory is accepted.
- A symlink or non-directory staging root fails closed with `FileSystemException`.
- Added regression coverage for a symlink staging root and a missing staging root.

## Safety boundary
This validates the final staging-root path component only. It does not eliminate races after inspection or symlinks in ancestor path components. Filesystem and platform-specific behavior still requires Android/iOS testing.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
