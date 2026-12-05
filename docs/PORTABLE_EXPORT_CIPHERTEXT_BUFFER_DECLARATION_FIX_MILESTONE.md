# Portable Export Ciphertext Buffer Declaration Fix

## Change

Fixed a compile-time source defect in `EncryptedAttachmentService.exportPortableKeyEnvelope`.
The method declared `encryptedBytes` but assigned, encoded, and cleared `cipherText`.
The declaration now consistently uses `cipherText`, matching the AES-GCM output buffer
and the existing cleanup logic. The portable envelope format and cryptographic settings
are unchanged.

## Regression coverage

- Added a Python source-contract assertion that the ciphertext buffer is declared and
  consistently referenced, with no stale `encryptedBytes` identifier in this method.
- Added a Dart source-contract test for the same declaration/use/cleanup contract.

## Validation limitations

Python tooling tests validate source contracts only. Flutter/Dart SDK is not available
in this environment, so Dart tests, `flutter analyze`, Android/iOS builds, and runtime
cryptographic tests were not executed. The fix addresses a source-level undefined
identifier; it does not establish full build or device readiness.
