# Portable Export Envelope Output Buffer Cleanup

## Changes

- Moved receipt-key acquisition and extraction inside the `try/finally` cleanup scope.
- Explicitly clear the extracted receipt-key and UTF-8 master-password buffers.
- Explicitly clear temporary salt, nonce, AAD, ciphertext, authentication-tag, and JSON UTF-8 buffers.
- Preserve the existing portable envelope fields, PBKDF2-HMAC-SHA256 iteration count (310,000), HKDF info string, AES-GCM use, and profile-bound AAD.
- Added Python source-contract tests for cleanup ordering and buffer coverage.

## Validation limits

The Python tests inspect source contracts only. They do not execute Dart code or cryptographic operations. Flutter/Dart tests, `flutter analyze`, Android/iOS builds, and device tests remain unrun because the SDK/toolchains are unavailable in this environment. Runtime-managed `SecretKey` objects and internal cryptography-library copies are not guaranteed to be zeroized by these changes.
