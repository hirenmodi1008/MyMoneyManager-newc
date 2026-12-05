# Durable Recovery Marker Schema Validation Milestone

## Changes
- Durable recovery markers now use an explicit allowlist of supported fields.
- Required base fields and optional cleanup-completion fields are checked against marker status.
- Cleanup deletion flags must be booleans, and the cleanup completion timestamp must parse as a date/time.
- Verified attachment counts must be non-negative.
- Verified table-count keys must be safe identifier-shaped names and values must be non-negative integers.
- Added regression tests for unknown fields, negative attachment counts, cleanup flags on the wrong status, and unsafe table-count keys.

## Safety boundary
This is structural/schema validation only. It does not cryptographically authenticate a marker or prove that filesystem artifacts are trustworthy. Recovery remains read-only during inspection; invalid markers are preserved for manual review.

## Validation status
The ZIP archive is checked for structural integrity. Flutter formatting, analyzer, build, and tests were not run because the Flutter SDK is unavailable in this environment.
