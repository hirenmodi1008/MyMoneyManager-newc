# Stored Receipt Key SecretKey Buffer Cleanup

## Change

`EncryptedAttachmentService._getKey()` decodes the stored 256-bit receipt key into a temporary working buffer. The method now constructs the cryptography `SecretKey` inside a `try` block and clears the decoded working buffer in `finally`. The invalid-length path continues to clear the decoded bytes before throwing.

## Compatibility

The stored key encoding, 32-byte key length, secure-storage key name, and cryptographic algorithms are unchanged. The returned `SecretKey` remains available to the caller for the requested cryptographic operation.

## Validation

Python tooling tests include source-contract checks for both the valid and invalid paths. Dart source-contract tests are included but have not been run because the Flutter/Dart SDK is unavailable in this environment. No Flutter analyze, APK/iOS build, or physical-device test is claimed.

## Memory limitation

This clears the application-owned decoded working buffer. It does not guarantee zeroization of copies held internally by the Dart runtime or cryptography implementation, nor does it clear the returned `SecretKey` while a caller is using it.
