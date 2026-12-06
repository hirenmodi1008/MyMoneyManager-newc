# Bounded Receipt Payload Buffer Cleanup

## Change

`EncryptedAttachmentService._readBoundedReceiptPayload` now creates the returned `Uint8List` copy inside a `try` block and clears the temporary buffer returned by the file handle in a `finally` block. The cleanup therefore runs after a successful copy and when size validation or copy creation throws. The file handle continues to close in its outer `finally` block.

## Preserved behavior

- The existing 15 MiB plus 28-byte encrypted payload bound is unchanged.
- Advertised file length and actual read length must still match.
- The caller still receives an independent `Uint8List` containing the encrypted payload.
- No encryption format, key derivation, or database behavior changed.

## Validation

Python tooling source-contract tests cover copy ordering, cleanup on error paths, and file-handle closure. A Dart source-contract test was added but has not been executed because the Flutter/Dart SDK is unavailable in the environment. This does not establish runtime behavior or device-level validation. The encrypted payload is ciphertext, so this is defensive temporary-buffer hygiene rather than plaintext-key cleanup.
