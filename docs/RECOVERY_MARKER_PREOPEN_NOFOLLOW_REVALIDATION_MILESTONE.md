# Recovery Marker Pre-Open No-Follow Revalidation Milestone

## Changes
- Pending recovery marker entries are rechecked with `FileSystemEntity.type(..., followLinks: false)` immediately before opening.
- Durable recovery marker entries receive the same pre-open regular-file check.
- Entries that are missing, links, or not regular files are rejected by the inspection path.
- This supplements the existing no-follow directory enumeration and bounded reads.

## Safety boundary
This narrows the replacement window between directory enumeration and file opening. Dart's `File.open` does not expose an atomic `O_NOFOLLOW` option here, so a time-of-check/time-of-use race is still possible. This is not a complete symlink-race defense and needs platform-specific validation.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
