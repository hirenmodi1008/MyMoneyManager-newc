# Profile & Secure Database Foundation Milestone

## Added
- Immutable profile model with opaque random UUIDv4 identifiers.
- Dynamic profile registry contract and lifecycle rules: create, list, select, rename, archive.
- Duplicate active-name validation and protection against archiving the final active profile.
- Profile ownership guard for database handles, to reject stale handles after profile switching.
- Per-profile key-store contract for Android Keystore / iOS Keychain adapters.
- Per-profile database factory contract for encrypted database adapters.
- Unit-test source for registry lifecycle and isolation-oriented behavior.

## Security boundary (important)
This milestone does **not** yet encrypt the profile registry or create encrypted SQLite databases. It defines contracts only. No plaintext or fake in-memory key fallback is supplied as a production implementation. Until native key adapters and a vetted SQLCipher-compatible database adapter are implemented and tested on both platforms, secure profile storage must not be enabled for real financial data.

## Next
1. Implement platform key wrapping (Android Keystore and iOS Keychain).
2. Select and verify one SQLCipher-compatible Flutter database package for Android and iOS.
3. Implement encrypted registry persistence and one database file per profile.
4. Add integration tests proving profile A cannot read/write profile B.
5. Add crash-safe profile creation, archive and deletion flows.

## Verification
Flutter SDK was not available in the authoring environment. `flutter analyze`, `flutter test`, Android build and iOS build have not been run. The included tests are test source, not passed test results.
