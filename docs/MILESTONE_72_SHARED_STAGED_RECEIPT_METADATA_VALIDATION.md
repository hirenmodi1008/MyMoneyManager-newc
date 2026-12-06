# Milestone 72: Shared Staged-Receipt Metadata Validation

## Change

Introduced one private `_hasValidReceiptMetadata()` validator in
`VerifiedFileStagingAdapter`. It checks the non-negative receipt length,
normalized absolute stage path, allowed stage filename, and lowercase
64-character SHA-256 digest.

Both `openVerified()` and `readVerifiedBytes()` now use this same validator.
The bounded snapshot method separately checks its caller-provided memory
limit and that the receipt length fits within that limit.

Added a regression assertion that a negative `maximumBytes` value is rejected
with `ArgumentError`.

## Why

Previously, the two read APIs repeated the receipt metadata checks separately.
A shared helper reduces the chance that one API accepts metadata the other
rejects after a future change.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Native C++ host suite: run; it does not exercise the Dart changes.
- Flutter/Dart tests and analyzer: not run if the SDK is unavailable.
- Android/iOS builds: not run.

## Limitations

This is metadata-validation consistency only. It does not remove Dart's
path-check/open race, provide `O_NOFOLLOW`, or enable a receipts-directory
transaction.
