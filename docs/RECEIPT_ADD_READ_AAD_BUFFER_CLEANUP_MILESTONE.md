# Receipt Add/Read AAD Buffer Cleanup Milestone

## Change

`EncryptedAttachmentService.add()` and `read()` now retain their profile/transaction
AES-GCM associated-data (AAD) bytes in method-owned buffers. Each method clears
that buffer in its existing `finally` block, including when key acquisition,
encryption, decryption, or later work throws.

## Compatibility

- AAD content remains `profileId|transactionId`.
- AES-GCM algorithm, nonce, ciphertext layout, authentication tag, and receipt
  file format are unchanged.
- No database schema or backup format changes are included.

## Validation

The added Python and Dart tests are source-contract checks. Python tooling tests
can run in this environment. Dart/Flutter tests, `flutter analyze`, platform
builds, and device-level encryption/decryption tests require a Flutter SDK and
platform toolchains and have not been run here.

Clearing these application-owned AAD buffers does not guarantee zeroization of
copies made internally by the Dart runtime or cryptography library.
