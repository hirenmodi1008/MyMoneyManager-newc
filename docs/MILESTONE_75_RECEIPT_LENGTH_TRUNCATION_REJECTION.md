# Milestone 75: Receipt Length Truncation Rejection

## Change

Added a regression test for a staged file that becomes shorter than its
authenticated receipt length after staging.

The test stages a payload, truncates the staged copy by three bytes, and
checks that:

- the actual file length is below the receipt length;
- `verify()` rejects the shortened content;
- `readVerifiedBytes()` rejects it even when the caller's maximum snapshot
  bound is otherwise sufficient; and
- the changed staged file remains untouched for review.

This complements the previous milestone's oversized-file test and the
same-length digest-tampering test.

## Production behavior

No production code changed in this milestone. It tests the existing final
length-and-digest comparison in both verified-reader paths.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Native C++ host suite: run; it does not exercise the Dart test.
- Flutter/Dart tests and analyzer: not run if the SDK is unavailable.
- Android/iOS builds: not run.

## Limitations

The test covers a file already truncated before verification starts. It does
not establish guarantees against concurrent mutation while a consumer is
reading, nor does it remove Dart's path-check/open race.
