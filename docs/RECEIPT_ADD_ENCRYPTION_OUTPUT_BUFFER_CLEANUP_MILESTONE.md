# Receipt Add Encryption Output Buffer Cleanup

## Change

`EncryptedAttachmentService.add()` now keeps the AES-GCM nonce, associated-data bytes, ciphertext, and authentication-tag bytes in named temporary buffers. It copies them into one exactly sized payload buffer using `setRange`, avoiding the prior untracked spread-list allocation. The plaintext and encryption-output temporaries are cleared in the encryption `finally` block. The serialized payload remains available only through the existing file/database operation scope and is cleared by its existing `finally` block.

## Compatibility

The stored payload layout remains `nonce || ciphertext || authentication tag`. AES-GCM, AAD contents, receipt paths, and the 15 MiB source limit are unchanged.

## Validation

Python source-contract tests cover named buffer ownership, exact payload assembly, cleanup, and retained payload cleanup. These checks do not execute Dart or cryptographic operations. Flutter/Dart tests, analyzer, builds, and device tests must be run in a Flutter-enabled environment.
