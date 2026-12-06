# Profile migration and isolation integration tests milestone

## Scope

This milestone extends device-level SQLCipher integration coverage. It does not change the production schema or database implementation.

## Added integration coverage

- Create two independent encrypted profiles.
- Insert a transaction with the same transaction ID and account ID into each profile, using different amounts and notes.
- Verify each profile returns only its own transaction values.
- Verify constructing a repository with a profile ID that does not match the database handle is rejected before the query runs.
- Build a real SQLCipher database at schema version 6, insert a legacy row, then open it through the current version 7 factory.
- Verify the version 7 stable transaction-history index exists, the superseded version 6 index is removed, and the legacy row remains available.
- Verify SQLCipher integrity after migration.
- Verify the embedded profile metadata is advanced from schema version 6 to 7 during migration, and unit coverage checks that metadata is not rewritten when no migration is needed.

## Files changed

- `integration_test/profile_sqlcipher_test.dart`
- `lib/core/database/finance_schema.dart` (persist the target schema version in profile metadata after a successful versioned migration)
- `test/core/database/finance_schema_migration_test.dart`
- `docs/PROFILE_MIGRATION_AND_ISOLATION_INTEGRATION_TESTS_MILESTONE.md`

## Verification status

- Tests are authored but have not been executed in this environment.
- Flutter/Dart SDK and Android/iOS device execution are unavailable here.
- Run the integration test on both Android and iOS. Do not mark this milestone device-verified until both runs pass.

## Commands

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter test integration_test/profile_sqlcipher_test.dart -d <android-device-id>
flutter test integration_test/profile_sqlcipher_test.dart -d <ios-device-id>
```
