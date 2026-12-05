# Milestone 89: Post-Authentication Journal Recheck

## Production change
Fresh reauthentication now reads the compensation journal digest both before and after candidate authentication. The second read must also be a canonical 64-character lowercase SHA-256 hex digest matching the reviewed digest. A journal change or read failure during authentication blocks authorization.

This closes a time-of-check/time-of-use gap in the review gate where the journal could otherwise change after the initial digest check but before review-only authorization was returned.

## Tests added
- Journal digest changes between the pre-authentication and post-authentication reads.
- The post-authentication journal read throws an exception.
- Both cases must return a blocked result and provide no selected generation.

## Limits
This is a detection and fail-closed check, not an atomic filesystem lock. It does not eliminate all filesystem races or replace native descriptor-based transaction safeguards. The gate remains review-only and cannot mutate files or unlock a profile.

Flutter/Dart tests and builds require the Flutter SDK and were not run in this environment. Python source-contract tests and native C++ host tests do not replace Dart tests, Android/iOS builds, or device testing.
