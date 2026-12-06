# Encrypted Profile Registry Milestone

## Implemented in source
- AES-256-GCM authenticated encryption for the profile registry payload.
- Profile ID, display name, creation timestamp, icon, colour and archive state are serialized only inside ciphertext.
- A random 256-bit registry key is persisted through `flutter_secure_storage` (Android secure-storage integration / iOS Keychain integration).
- Versioned binary envelope: magic, version, 96-bit nonce, 128-bit authentication tag and ciphertext.
- Authenticated header as GCM additional authenticated data.
- Atomic-style temp write and previous-file rollback around registry replacement.
- Duplicate IDs and malformed registry entries are rejected.
- Tests authored for round-trip, plaintext-name absence, tampering, truncation and serialized writes.

## Security boundaries and limitations
- The fixed registry filename, ciphertext length, file existence and access timing are not hidden.
- The key provider uses the Flutter secure-storage plugin. This source does not independently prove StrongBox/hardware-backed storage on every Android device or a specific iOS Keychain accessibility class.
- A lost/unavailable secure-storage key makes this registry unreadable. Registry key recovery/rotation and a user-controlled offline recovery process are not implemented here.
- Registry encryption does not itself encrypt backups, logs, OS-level screenshots, compromised-device memory, or unrelated app metadata.
- The registry currently stores profile records only. Persisting the active profile selection securely is a separate follow-up.
- The ProfileRegistry API remains responsible for lifecycle validation; this store only provides encrypted persistence.

## Verification status
- Source files and ZIP archive integrity can be checked locally.
- Flutter/Dart SDK is not available in this environment, so `flutter pub get`, `dart analyze`, unit tests, Android build, iOS build and device tests have not been run.
- Do not treat this milestone as build-verified or production-ready.
