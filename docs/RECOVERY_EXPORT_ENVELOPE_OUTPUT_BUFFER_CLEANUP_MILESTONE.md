# Recovery Export Envelope Output Buffer Cleanup

## Change

`EncryptedAttachmentService.exportRecoveryKeyProtectedEnvelope()` now retains references to its temporary nonce, ciphertext, and authentication-tag buffers and clears them in the method's `finally` block. The receipt-key and recovery-key byte buffers continue to be cleared there as well.

The portable recovery-envelope JSON/base64 representation, AES-GCM algorithm, AAD, and key format are unchanged. The output string remains available to the caller; only temporary byte buffers are cleared after encoding.

## Validation

- Added Dart source-contract coverage for cleanup placement.
- Added Python source-contract coverage.
- These checks verify source structure, not cryptographic runtime behavior.
- Flutter/Dart tests, `flutter analyze`, platform builds, and device tests have not been run in this environment.
- Clearing application-owned buffers does not guarantee zeroization of copies retained internally by the Dart runtime or cryptography library.
