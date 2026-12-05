# Milestone 74: Receipt Length Overrun Rejection

## Change

Added a regression test for staged content that grows beyond its authenticated
receipt length after staging.

The test stages a short payload, appends extra bytes, and verifies that:

- the staged file is now longer than the receipt's expected length;
- `verify()` rejects it;
- `readVerifiedBytes()` rejects it even when the caller's maximum snapshot
  bound is large enough; and
- both checks leave the changed staged file untouched for review.

This specifically exercises the early overrun guard, independently of the
same-length digest-tampering test added in the previous milestone.

## Production behavior

No production code changed in this milestone. It tests the existing length
guard in both verified-reader paths.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Native C++ host suite: run; it does not exercise the Dart test.
- Flutter/Dart tests and analyzer: not run if the SDK is unavailable.
- Android/iOS builds: not run.

## Limitations

The test covers a staged file that is already oversized when read begins. It
does not prove behavior under concurrent writes or remove Dart's
path-check/open race.
