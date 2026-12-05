# Milestone 64: Streamed Post-Copy Inspection

## Change

Implemented the `_inspectRegularFile()` helper used by the staging adapter's
post-copy verification step.

The helper:
- rejects a path that is not reported as a regular file when checked without
  following links;
- opens the file once for inspection;
- reads in 64 KiB chunks;
- calculates exact byte length and SHA-256 from that same open handle;
- closes the handle on success and failure; and
- returns only the measured length and digest.

This avoids loading the complete staged artifact into memory during the
post-copy check and makes the existing `stage()` call site complete.

## Safety boundary

The no-follow path type check and open are separate operations. Dart does not
provide portable `O_NOFOLLOW` or descriptor-relative opens, so a race remains.
This does not provide atomic promotion, portable file and parent-directory
fsync, or a receipts-directory transaction.

## Validation

- Static source checks: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run because SDK is unavailable.
- Android/iOS builds: not run.
- Native C++ host tests do not exercise this Dart helper.
