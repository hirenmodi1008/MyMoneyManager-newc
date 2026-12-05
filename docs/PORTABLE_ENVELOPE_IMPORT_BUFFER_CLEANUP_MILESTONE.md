# Portable Receipt-Key Envelope Import Buffer Cleanup

## Change

`EncryptedAttachmentService.importPortableKeyEnvelope()` now owns the decoded envelope bytes, salt, nonce, ciphertext, authentication tag, and decrypted receipt-key buffer for the duration of the import operation. The method clears those mutable buffers in `finally`, alongside the UTF-8 master-password buffer.

The decrypted key is written to secure storage before its temporary buffer is cleared. The existing profile binding, envelope size and field validation, PBKDF2-HMAC-SHA256 iteration count (310,000), HKDF context, AES-GCM authentication, and no-overwrite behavior remain unchanged.

## Validation

A Dart source-contract test and a Python tooling source-contract test were added. Python tooling tests can validate expected source structure, but they do not execute Dart code or prove runtime zeroization. Flutter/Dart tests, `flutter analyze`, platform builds, and device testing were not run because the Flutter/Dart and platform SDKs are unavailable in this environment.

Dart runtime and cryptography-library internal copies of key material may remain outside the buffers explicitly cleared by this method.
