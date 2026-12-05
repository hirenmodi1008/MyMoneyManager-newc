# Cross-platform SQLCipher and secure key storage milestone

## Implemented in source

- `FlutterSecureProfileKeyStore` creates a random 256-bit key per profile and stores its Base64 representation through `flutter_secure_storage`.
- On Android, the plugin uses its Android encrypted-storage implementation. On iOS, it uses Keychain. This is not a claim that every device uses StrongBox or that the raw database key is hardware-bound.
- `SqlCipherProfileDatabaseFactory` opens one SQLCipher database file per opaque profile ID with `sqflite_sqlcipher`.
- Each database contains a metadata row bound to its owning profile ID. The handle checks both `PRAGMA integrity_check` and profile ownership.
- `SecureProfileDatabaseProvisioner` creates the key and database with cleanup if provisioning fails. It deletes the database before deleting its key.
- An Android ProGuard keep rule is included for SQLCipher release builds.
- An integration test source covers encrypted file header, reopen, and cross-profile key rejection.

## Platform/package basis

The selected SQLCipher plugin documents Android and iOS support, SQLCipher 4.x, and `openDatabase(..., password: ...)`. Version 3.2.1 is selected to remain compatible with the project's Flutter 3.27+ baseline. `flutter_secure_storage` provides Android encrypted storage and iOS Keychain integration. See package documentation:

- https://pub.dev/packages/sqflite_sqlcipher
- https://pub.dev/packages/flutter_secure_storage

## Important limitations

- The profile registry itself is not encrypted by this milestone. Do not put financial details in it; a separate encrypted registry is still required.
- The finance schema is present in source and currently includes profile metadata, accounts, categories, transactions, budgets, ledger, attachments, recurring rules and audit events. Device-level migration and CRUD verification are still required.
- The current key storage uses the secure-storage plugin. Hardware-backed key wrapping, StrongBox availability, biometric-gated key release, recovery-key flows and key rotation require separate work and device verification.
- The integration test is source only. It must be run on Android and iOS devices/simulators after native runners are generated.
- iOS Keychain backup/migration behavior and Android app restore behavior need explicit policy and tests. Database files must not be restored without their corresponding profile key.
- Never log the key, passphrase, SQLCipher open arguments, or sensitive database contents.

## Setup and verification

1. Generate native runners with `flutter create . --platforms=android,ios`.
2. Run `flutter pub get`.
3. Confirm generated Android release config references `android/app/proguard-rules.pro` (or merge its rule into the configured ProGuard file).
4. Run `flutter analyze` and `flutter test`.
5. Run `flutter test integration_test/profile_sqlcipher_test.dart -d <device-id>` separately on Android and iOS.
6. Verify the database file does not begin with the plaintext SQLite header, wrong keys fail, and a correct key opens only its own profile.

No Flutter SDK was available in the authoring environment, so dependency resolution, analysis, tests, and native builds have not been executed here.
