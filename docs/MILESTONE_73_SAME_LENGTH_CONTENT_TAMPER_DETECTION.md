# Milestone 73: Same-Length Content Tamper Detection

## Change

Added a regression test that stages an eight-byte payload, then replaces the
staged file with different content of exactly the same length.

The test confirms that:

- the staged file's byte length still equals the receipt length;
- `verify()` rejects the changed content; and
- `readVerifiedBytes()` also rejects it.

This isolates the digest-integrity check from the length-mismatch check. The
test uses same-length ASCII strings so character count and byte count agree.

## Production behavior

No production code changed in this milestone. The test exercises the existing
SHA-256 verification in both verified-reader paths.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Native C++ host suite: run; it does not exercise the Dart test.
- Flutter/Dart tests and analyzer: not run if the SDK is unavailable.
- Android/iOS builds: not run.

## Limitations

This test validates detection after staged-file content has been changed. It
does not eliminate path-check/open races or guarantee protection against
concurrent writes while a consumer is using an already-open file handle.
