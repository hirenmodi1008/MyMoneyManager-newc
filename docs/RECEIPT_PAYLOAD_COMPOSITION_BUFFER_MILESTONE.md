# Receipt Payload Composition Buffer Milestone

## Change

`EncryptedAttachmentService.add()` previously composed the persisted receipt
payload with a growable list spread (`[...nonce, ...cipherText, ...mac]`) and
then copied that list into a `Uint8List`. This created an additional temporary
copy of the encrypted payload that was not explicitly cleared.

The service now uses `_composeReceiptPayload()` to allocate one fixed-size
`Uint8List` and copy the nonce, ciphertext, and authentication tag directly
into their final offsets. If composition fails, the partially populated output
buffer is cleared before the error is rethrown. The existing outer `finally`
continues to clear the completed payload after storage/database processing.

## Compatibility

The persisted byte layout remains unchanged: 12-byte nonce, ciphertext, then
16-byte AES-GCM authentication tag. No database schema, encryption algorithm,
key derivation, AAD, or receipt format version changes were made.

## Validation

Python tooling source-contract tests cover fixed-size allocation, direct range
copies, removal of the spread-list copy, and partial-buffer cleanup. A Dart
source-contract test was added but cannot be executed in this environment
because Flutter/Dart SDK is unavailable. This is not runtime cryptographic or
filesystem testing.
