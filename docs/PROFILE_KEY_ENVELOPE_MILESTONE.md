# Profile database key envelope milestone

This milestone adds a standalone AES-256-GCM envelope service for random 32-byte SQLCipher profile keys.

- Derives a wrapping key from the existing master credential salt using PBKDF2-HMAC-SHA256 (310,000 iterations), then HKDF-SHA256 domain separation.
- Uses a fresh 96-bit nonce for every envelope.
- Binds the envelope to its profile ID and format version through authenticated additional data (AAD).
- Stores only the encrypted envelope in FlutterSecureStorage through `FlutterSecureProfileKeyEnvelopeStore`.
- Rejects malformed lengths, unsupported versions, wrong passwords, tampering, and profile-ID substitution.

## Important scope

This is a new primitive and storage adapter only. It is not yet wired into `SecureProfileDatabaseProvisioner`, `ProfileKeyStore`, the app router, or an app-wide lock state. Existing `FlutterSecureProfileKeyStore` remains present and still stores raw random DB keys in platform secure storage. Do not claim that existing profiles have migrated or that the full app is protected by master-password wrapping. Migration and atomic key rotation are separate future work.

The method name `verifiedMasterPassword` documents a caller contract. This class does not independently verify the password record's verifier before deriving the wrapping key. The caller must first call `MasterCredentialService.verify` and only then invoke wrap/unwrap.
