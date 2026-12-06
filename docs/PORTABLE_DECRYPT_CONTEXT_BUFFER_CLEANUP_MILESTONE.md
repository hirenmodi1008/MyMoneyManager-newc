# Portable Decrypt Context Buffer Cleanup Milestone

## Change

`decryptPortableReceiptKeyEnvelope()` now retains explicit references to the temporary HKDF `info` and AES-GCM associated-data (AAD) byte buffers. Both are cleared in the method's existing `finally` block.

## Preserved behavior

- PBKDF2-HMAC-SHA256 remains at 310,000 iterations.
- HKDF parameters and context string are unchanged.
- AES-GCM envelope format, nonce, ciphertext, MAC, and AAD content are unchanged.
- On successful decryption, ownership of the 32-byte receipt-key buffer still transfers to the caller. The caller remains responsible for clearing that returned buffer.
- Failed decryption continues to clear any plaintext key buffer owned by this method.

## Validation

Python source-contract checks verify that the context buffers are allocated, passed to their cryptographic operations, and cleared in `finally`, while successful key ownership transfer remains intact. A Dart source-contract test was added but requires the Flutter/Dart test environment to execute.

No claim is made that internal copies held by the Dart runtime or cryptography package can be zeroized.
