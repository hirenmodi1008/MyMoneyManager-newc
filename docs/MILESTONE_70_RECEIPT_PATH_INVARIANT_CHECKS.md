# Milestone 70: Receipt Path Invariant Checks

## Change

Added a shared receipt-path invariant check to `VerifiedFileStagingAdapter`.
Before `openVerified()` or `readVerifiedBytes()` opens the staged path, it now
requires that the receipt path:

- is non-empty;
- is absolute;
- is already normalized (normalizing it must not change the string); and
- ends in a generated `.stage` filename accepted by
  `RestoreGeneratedNameValidator`.

The check complements the private receipt constructor and prevents malformed
or unexpected receipt paths from being consumed if an invalid receipt is ever
introduced inside the library boundary. Tests now assert that stage() returns
an absolute, normalized generated path.

## Safety boundary

A valid normalized path is not proof that every parent component is safe.
The separate no-follow type check and open still have a TOCTOU race. Dart does
not provide portable `O_NOFOLLOW` or descriptor-relative open semantics.
This does not implement atomic promotion, portable file and parent-directory
fsync, or a receipts-directory transaction.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run because SDK is unavailable.
- Android/iOS builds: not run.
- Native C++ host tests do not exercise this Dart change.
