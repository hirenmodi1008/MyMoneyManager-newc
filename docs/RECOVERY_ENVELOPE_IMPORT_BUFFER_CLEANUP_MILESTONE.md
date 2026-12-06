# Recovery Envelope Import Buffer Cleanup

## Scope

Hardened `EncryptedAttachmentService.importRecoveryKeyProtectedEnvelope` without changing the recovery-envelope format or cryptographic parameters.

## Changes

- Decode the outer base64url envelope into an explicitly owned byte buffer and clear it in `finally`.
- Retain explicit references to the decoded nonce, ciphertext, and authentication-tag buffers and clear each in `finally`.
- Preserve cleanup of the decoded recovery key and decrypted receipt key.
- Keep profile binding, decoded-length checks, AES-GCM authentication, and refusal to overwrite an existing receipt key unchanged.

## Validation

The Python tooling suite includes source-contract checks for cleanup placement, existing validation, and authentication handling. These checks do not execute Dart code or exercise cryptographic runtime behavior.

Flutter/Dart SDK and mobile build tooling are not available in this environment, so Dart tests, `flutter analyze`, Android/iOS builds, and device tests were not run.
