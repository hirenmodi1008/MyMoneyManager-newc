# Milestone 77: Staging Digest Contract Test Alignment

## Finding

The Python source-contract test for `VerifiedFileStagingAdapter.stage()` had
two stale assertions from an earlier implementation shape:

- it expected `sourceDigest`, while the current streaming-copy implementation
  names the digest `copiedDigest`;
- it expected `stagedLength` and `stagedDigest`, while the current
  implementation uses `copiedLength` and `copiedDigest`, then performs a
  separate `_inspectRegularFile()` pass with `expectedLength` and
  `expectedSha256`.

The Dart implementation was inspected and the contract assertions were
updated to reflect its current names and verification stages.

## Change

Updated `test/tooling/test_restore_compensation_filesystem_adapters.py` to
assert:

- `copiedLength != expectedLength`;
- `copiedDigest != expectedSha256`;
- the post-copy inspection receives `expectedLength` and `expectedSha256`; and
- the streaming SHA-256 hash sink remains in use.

No production Dart code was changed.

## Validation

- Targeted Python contract test: run and reported separately.
- Full Python tooling unittest suite: run and reported separately.
- Native C++ host suite: run; it does not validate Dart source semantics.
- Flutter/Dart tests and analyzer: not run if the SDK is unavailable.
- Android/iOS builds: not run.

## Scope and limitations

This is a test/source alignment change only. It does not change staging
behavior, filesystem race guarantees, database formats, encryption, or restore
execution capability.
