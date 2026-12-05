# Receipt Key Envelope Import Context Buffer Cleanup

## Scope

This milestone hardens temporary byte-buffer cleanup in the portable and recovery-key-protected receipt-key envelope import paths.

## Changes

- Portable envelope import now stores the HKDF `info` bytes in a tracked buffer and clears that buffer in the method's `finally` block.
- Portable envelope import now stores the profile-bound AES-GCM associated-data bytes in a tracked buffer and clears them in the same `finally` block.
- Recovery-key envelope import now stores its profile-bound AES-GCM associated-data bytes in a tracked buffer and clears them in its `finally` block.
- Existing password, recovery key, decoded envelope, salt, nonce, ciphertext, MAC, and decrypted-key cleanup remains in place.
- Envelope fields, profile binding, PBKDF2 parameters, HKDF parameters, AES-GCM format, and persisted key representation are unchanged.

## Validation

Python tooling tests verify the source-level ownership, use, and `finally` cleanup contracts. A Dart source-contract test is added for both import paths.

The Dart test has not been executed unless a Flutter/Dart SDK is available. These checks do not establish runtime zeroization inside the cryptography package or Dart runtime, and they are not substitutes for integration tests of encryption/decryption.
