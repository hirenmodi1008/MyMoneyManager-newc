# Milestone 66: Staging Failure Evidence Contract

## Change

Added an integration test that makes the staging adapter's failure behavior
explicit and protects it against accidental cleanup or promotion changes.

The test verifies two distinct failure points:

1. **Source length mismatch:** detected from the opened source before the
   destination staging file is created. No staging artifact is left behind.
2. **Digest mismatch after copy:** the bytes have already been written to the
   exclusive staging file. The adapter deliberately preserves that file as
   evidence, returns no verified receipt, and does not create/promote the
   canonical destination.

This codifies the existing implementation's behavior rather than changing
its data-handling semantics.

## Safety boundary

Preserved failure evidence must not be treated as verified input or promoted.
Dart still lacks portable `O_NOFOLLOW` and descriptor-relative open semantics.
No atomic promotion, portable file and parent-directory fsync, or
receipts-directory transaction is implemented.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run because SDK is unavailable.
- Android/iOS builds: not run.
- Native C++ host tests do not exercise this Dart test or implementation.
