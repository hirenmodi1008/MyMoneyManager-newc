# Master Password Rotation Crash-Recovery Testing Milestone

## Scope

This milestone adds deterministic fault-injection coverage for interrupted master-password rotation. It does not claim physical-device crash testing.

## Recovery contract under test

The rotation service writes its journal before changing profile key envelopes. The stored credential record determines the recovery direction:

- If the stored credential matches the old record, recovery restores every old envelope.
- If the stored credential matches the new record, recovery installs every new envelope.
- If the credential matches neither record, recovery throws and must not delete the journal. Profile unlock must remain blocked by the caller until recovery succeeds.

After successful recovery, the journal is deleted. A second recovery call must report that no pending rotation exists.

## Added automated test scenarios

`test/core/security/master_password_rotation_service_test.dart` now supports injected storage failures and includes tests for:

1. A profile-envelope write failing after an earlier profile was updated, with rollback also failing. Recovery must restore the old envelopes and preserve the old password.
2. The new credential being persisted before the storage call reports failure, followed by a failed rollback credential write. Recovery must detect the new credential and roll forward all new envelopes.
3. Corrupt journal data. Recovery must fail closed and retain the journal for diagnosis or a controlled recovery path.
4. Idempotent recovery after a successful recovery pass.

## Validation status

- Test source added and manually reviewed for the intended injected write sequence.
- Flutter test execution: not run. Flutter SDK is not installed in the build environment.
- Dart analyzer and formatter: not run. Dart SDK is not installed in the build environment.
- Android Keystore and iOS Keychain device testing: not run.
- Force-stop / process-kill testing on physical devices: not run.

## Remaining production validation

Before release, run the Flutter tests and perform device tests on supported Android and iOS versions. Include process termination at each durable write boundary, low-storage conditions, secure-storage failures, app upgrade/restart recovery, and multiple active plus archived profiles. Confirm that every profile remains locked until recovery completes.

The journal is currently stored as one secure-storage value. Its maximum practical size and behavior for large profile counts must be measured on target Android and iOS devices; this milestone does not establish platform size limits.
