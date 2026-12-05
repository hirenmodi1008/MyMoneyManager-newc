# Master-password database provisioning milestone

## Added

- `MasterPasswordProfileDatabaseProvisioner` connects master-password verification, AES-GCM profile-key envelopes, and the SQLCipher database factory.
- Profile creation generates a fresh 256-bit random database key in memory, wraps it for the selected profile, then creates and opens the SQLCipher database.
- Profile opening verifies the master password before unwrapping the profile-specific key and opening the database.
- Profile deletion removes the database first and removes its envelope only after database deletion succeeds.
- Creation rollback attempts to remove a partial database and then its envelope. If database deletion fails, the envelope is deliberately retained to avoid stranding a possibly existing database.

## Important limitations

- This is a new secure provisioning path. The older `SecureProfileDatabaseProvisioner` and `FlutterSecureProfileKeyStore` remain in the project for compatibility and must not be used for new profile creation. Existing profiles are not migrated automatically.
- Biometric authentication is not yet a key-unwrapping factor. The master password remains required by this provisioning API.
- The app-wide lock/session lifecycle, memory zeroization guarantees, password change/re-wrap workflow, and recovery-key-based profile-key recovery are not implemented here.
- A Dart `List<int>` cannot provide a guaranteed secure zeroization guarantee. Callers should minimize key lifetime and avoid logging or copying key material.
- Build and tests must be run with Flutter/Dart SDK and on real Android/iOS devices before production use.
