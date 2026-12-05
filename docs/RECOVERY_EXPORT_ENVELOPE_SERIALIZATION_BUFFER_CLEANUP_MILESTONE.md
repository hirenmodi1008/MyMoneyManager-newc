# Recovery Export Envelope Serialization Buffer Cleanup

## Change

`EncryptedAttachmentService.exportRecoveryKeyProtectedEnvelope()` now keeps the associated-data byte buffer and the JSON UTF-8 serialization buffer in the method cleanup scope. Both are cleared in `finally`, along with the previously-cleared receipt key, nonce, ciphertext, authentication tag, and recovery-key buffers.

The returned base64url envelope string remains the method output. The immutable JSON string created by `jsonEncode` and the returned envelope string cannot be explicitly zeroized by Dart; this change clears the mutable UTF-8 byte buffer only.

## Compatibility

No envelope fields, profile binding, AES-GCM parameters, nonce length, or key format were changed.

## Validation

Python tooling source-contract tests cover ownership and cleanup placement. Dart source-contract test added but not executed in this environment. Flutter/Dart SDK, analyzer, runtime cryptographic tests, Android/iOS builds, and device tests are not available here.
