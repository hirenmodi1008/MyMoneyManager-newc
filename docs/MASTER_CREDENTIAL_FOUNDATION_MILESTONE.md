# Master Credential Foundation

## Included
- `MasterCredentialService` creates and verifies a master passphrase.
- PBKDF2-HMAC-SHA256 with 310,000 iterations, a fresh 32-byte random salt, and a 256-bit verifier.
- Only a versioned verifier record is stored. The password itself is not persisted.
- Production storage adapter uses `flutter_secure_storage` (Android secure storage / iOS Keychain).
- Minimum passphrase length is 10 characters. Existing credentials cannot be silently overwritten.
- Malformed or unsupported verifier records fail closed.
- Unit-test source covers correct/wrong password, short password, overwrite protection, and malformed records.

## Security boundary and limitations
- This milestone verifies a passphrase; it does **not** yet unlock, wrap, or release SQLCipher profile keys.
- PBKDF2 is used here for broad package compatibility. Argon2id-based backup key derivation remains a separate requirement.
- No rate limiting, lockout policy, password-change flow, recovery reset flow, or UI is included yet.
- Secure-storage protection depends on OS/device configuration. This is not a guarantee against a compromised/rooted device or malware.
- Never log the password, salt/verifier record, or derived bytes.
- Do not describe this as complete app-lock security until key release is bound to this credential and biometric flow.

## Verification status
Flutter SDK availability is not assumed. Build, analyzer, and tests must be run in a Flutter-enabled environment before treating this milestone as compiled or tested.
