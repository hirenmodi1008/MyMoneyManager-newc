# Milestone 86: Canonical Journal Digest Validation

## Scope

This milestone hardens generation-comparison input validation by requiring a canonical SHA-256 digest for the compensation journal. This is a production Dart change.

## Production change

`RestoreCompensationGenerationDecisionPlanner.compare` now requires the shared journal digest to match exactly 64 lowercase hexadecimal characters. It continues to require both generation reports to carry the same digest.

This matches the digest representation produced by the generation authenticator (SHA-256 bytes rendered as two-digit lowercase hexadecimal). Empty, short, malformed, uppercase, or otherwise noncanonical values cannot be accepted as a journal fingerprint.

## Added regression tests

- A 63-character digest is rejected.
- A 64-character digest containing a non-hexadecimal character is rejected.
- Existing empty-digest rejection remains covered.

## Safety boundary

The planner remains read-only. This change does not enable recovery execution, profile unlocking, or artifact cleanup.

## Validation

- Focused Python planner contract tests: 10/10 passed.
- Full Python tooling suite: 488/488 passed.
- Native C++ host harness: 14/14 passed.
- ZIP integrity: checked after packaging.
- Flutter and Dart SDKs are unavailable in this environment. Dart tests and analyzer were not run.
- Android/iOS builds and physical-device tests were not run.

Python source-contract checks verify the new Dart validation and regression-test source. They do not compile or execute Dart.
