# Offline Recovery Key Milestone

## Added
- Cryptographically random 256-bit offline recovery key.
- AES-256-GCM authenticated wrapping of the registry encryption key.
- Versioned recovery envelope stored in app support storage.
- Recovery imports the unwrapped registry key into platform secure storage.
- Wrong keys and modified envelopes fail authentication.
- Existing recovery envelopes are not silently overwritten.
- Unit test source for recovery, wrong-key rejection, tampering, and duplicate setup.

## Security and product limitations
- The recovery key is returned as an unpadded Base64URL string (43 characters). A future UI must show it once, warn the user not to screenshot/share it, require explicit acknowledgement, and never log it.
- This is a random high-entropy recovery secret, not a memorable password. Store it offline.
- Recovery requires the recovery envelope to be present in app support storage or included in a future encrypted backup. Reinstall/device migration handling is not complete.
- Recovery key rotation, backup integration, biometric gating, and verified recovery UX remain future work.
- Secure-storage biometric access-control flags need native configuration and device tests.
- No Dart/Flutter compilation or tests were executed. This is source-only, not production-ready.

## Files
- `lib/core/security/registry_recovery_manager.dart`
- `lib/core/security/registry_encryption_key_provider.dart`
- `lib/core/security/flutter_secure_registry_key_provider.dart`
- `test/core/registry_recovery_manager_test.dart`
