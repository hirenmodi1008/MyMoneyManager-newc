# Transaction SQLCipher integration tests milestone

## Scope

The existing project already wires `SqlCipherProfileDatabaseFactory` into the application and creates the versioned finance schema per profile. This milestone does not reimplement SQLCipher. It adds device-level integration coverage proving that the existing transaction repository works against the encrypted database implementation rather than only the in-memory fake used by unit tests.

## Added integration coverage

- Create a real SQLCipher profile database and insert an account and expense transaction.
- Update amount, occurred-at timestamp and note through `TransactionRepository.updateDetails`.
- Soft-delete the transaction, repeat the delete, and verify only one soft-delete audit event exists.
- Restore the transaction and verify it leaves Bin and returns to the active list.
- Verify created, details-updated, soft-deleted and restored audit actions are persisted.
- Close and reopen the encrypted profile database, then verify the transaction and all four audit events remain persisted.
- Install a temporary SQLite trigger that rejects the soft-delete audit insert; verify the enclosing transaction rolls back the transaction's `is_deleted` update as well.

## Files changed

- `integration_test/profile_sqlcipher_test.dart`
- `docs/SQLCIPHER_PLATFORM_INTEGRATION.md` (corrected the outdated schema limitation)

## Verification status

- ZIP structure and CRC integrity: to be checked after packaging.
- Flutter tests, analyzer, formatter and Android/iOS native integration execution: not run in this environment because Flutter/Dart SDK and mobile device/simulator execution are unavailable.
- These tests must be run on both Android and iOS. The integration test uses `flutter_secure_storage` and the native `sqflite_sqlcipher` plugin, so a host-only fake database run is not a substitute.

## Commands for the next environment

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter test integration_test/profile_sqlcipher_test.dart -d <android-device-id>
flutter test integration_test/profile_sqlcipher_test.dart -d <ios-device-id>
```

Do not mark the milestone fully verified until the test file has passed on Android and iOS and the analyzer/build checks have completed.
