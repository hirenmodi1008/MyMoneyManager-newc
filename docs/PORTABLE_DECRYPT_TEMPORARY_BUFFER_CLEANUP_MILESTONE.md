# Portable Decrypt Temporary Buffer Cleanup Milestone

## Change

`decryptPortableReceiptKeyEnvelope` now retains its decoded envelope, salt,
nonce, ciphertext, and authentication-tag buffers in local variables and clears
them in `finally`. The UTF-8 master-password buffer continues to be cleared in
that same cleanup scope.

The decrypted 32-byte receipt key is returned to the caller on success. Its
ownership is explicitly transferred, so the function does not clear the
successful return value. If validation or decryption fails after plaintext has
been produced, the plaintext buffer is cleared before the error escapes.

## Compatibility

- Portable envelope JSON fields and version are unchanged.
- PBKDF2-HMAC-SHA256 remains at 310,000 iterations.
- HKDF and AES-GCM parameters and associated data are unchanged.
- The caller remains responsible for clearing the returned key bytes.

## Validation limits

Python tooling tests and source-contract tests verify source structure only.
They do not execute Dart code, cryptographic operations, or device behavior.
Flutter/Dart SDK and Android/iOS build toolchains are not available in this
workspace, so Dart tests, `flutter analyze`, builds, and device tests were not
run. Runtime/library-internal copies cannot be guaranteed to be zeroized.
