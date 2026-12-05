# Database security hardening and concurrent transaction milestone

## Scope

This milestone hardens the SQLCipher profile database factory against duplicate
concurrent opens and adds device-level coverage for key rejection and concurrent
transaction writes. It does not claim platform execution verification.

## Production change

- Added an in-flight open registry keyed by opaque profile ID.
- Concurrent callers opening the same profile now await the same future and
  receive the same database handle instead of racing to create multiple
  SQLCipher connections.
- The temporary Dart-side copy of the database key is cleared in a `finally`
  block after the native database open attempt.

## Added integration coverage

- An unrelated 256-bit key cannot open an existing profile database.
- Eight simultaneous opens of one profile resolve to one identical handle.
- Twenty-four concurrent transaction creates persist all transaction rows
  and their corresponding `created` audit events.

## Verification status

- ZIP archive integrity was checked after packaging.
- Flutter/Dart tests, formatter, analyzer, and Android/iOS device runs were not
  executed in this environment. These tests remain authored, not device-verified.
- Run the integration test on both Android and iOS before marking this
  milestone platform-verified.

## Commands

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter test integration_test/profile_sqlcipher_test.dart -d <android-device-id>
flutter test integration_test/profile_sqlcipher_test.dart -d <ios-device-id>
```
