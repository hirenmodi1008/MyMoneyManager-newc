# Milestone 65: Bounded Post-Copy Verification

## Change

Strengthened `_inspectRegularFile()` so it receives the authenticated expected
length and SHA-256 digest rather than returning an unrestricted measurement for
the caller to compare afterward.

- Stops reading and rejects immediately if the staged file grows beyond the
  authenticated expected length.
- At end-of-file, requires exact length and SHA-256 equality inside the helper.
- Continues to stream in 64 KiB chunks using one open handle.
- The helper returns an inspection receipt only after both authenticated
  values match.
- `stage()` now calls the helper with its authenticated expectations.

This bounds the amount of data hashed during post-copy verification and makes
it impossible for the helper to return a successful inspection result for a
larger-than-expected file.

## Safety boundary

Dart still lacks portable `O_NOFOLLOW` and descriptor-relative open semantics.
The path-check/open race remains. This does not implement atomic promotion,
portable file and parent-directory fsync, or a receipts-directory transaction.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run because SDK is unavailable.
- Android/iOS builds: not run.
- Native C++ host tests do not exercise this Dart implementation.
