# Receipt Read Temporary Buffer Cleanup

## Change

`EncryptedAttachmentService.read()` now clears its method-owned temporary
buffers in a `finally` block: the bounded encrypted payload copy, nonce copy,
ciphertext copy, and authentication-tag bytes. The decrypted plaintext buffer
is copied for the caller and then cleared in its own `finally` block. A damaged
short payload is also covered by the outer cleanup scope.

The caller's returned `Uint8List` remains independently allocated. Receipt
format, authenticated data, encryption algorithm, and key derivation are
unchanged.

## Validation

Python tooling source-contract tests cover the cleanup placement and failure
scope. The Dart source-contract test was added but is not claimed as executed
unless a Flutter/Dart SDK is available. These checks do not prove runtime
zeroization inside Dart or the cryptography package, and do not replace actual
Flutter tests, builds, or device testing.
