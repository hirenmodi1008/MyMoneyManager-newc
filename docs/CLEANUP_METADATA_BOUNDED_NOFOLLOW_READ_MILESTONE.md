# Cleanup Metadata Bounded No-Follow Read Milestone

## Code changes
- The verified cleanup executor no longer uses `exists()` followed by unbounded `readAsString()` for the recovery marker and restore journal.
- Before opening each metadata file, it checks the filesystem entity type with `followLinks: false` and requires a regular file.
- It reads at most the configured limit plus one byte, then rejects oversized input.
- It decodes UTF-8 strictly and requires a JSON object.
- Limits are 64 KiB for the recovery marker and 256 KiB for the restore journal.
- Existing snapshot and journal identity checks continue after parsing.

## Safety boundary
This narrows symlink and memory-exhaustion risks during cleanup metadata inspection. The type-check/open sequence is not atomic and does not eliminate TOCTOU races. The cleanup operation still needs device/platform testing and broader failure-injection tests.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
