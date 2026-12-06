# Receipt Add Nonce Failure Cleanup Milestone

## Change

`EncryptedAttachmentService.add()` now creates the encryption nonce inside the same `try/finally` region that owns the selected receipt's plaintext buffer. The nonce is nullable and is cleared when allocated. This closes the cleanup gap if secure random generation throws after the bounded source file has already been read.

## Preserved behavior

- The 15 MiB source-file limit and bounded read validation are unchanged.
- AES-GCM, associated data, nonce length, payload layout, and receipt storage format are unchanged.
- The caller-facing attachment API is unchanged.

## Validation

Python tooling tests include source-contract checks for nonce-generation ordering, nullable cleanup, and preserved encryption usage. These checks do not execute Dart code or simulate a failing secure random provider.

Flutter/Dart tests, `flutter analyze`, Android/iOS builds, and physical-device testing have not been run in this environment because the Flutter/Dart and native SDK toolchains are unavailable.
