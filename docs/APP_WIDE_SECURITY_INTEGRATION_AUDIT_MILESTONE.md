# App-Wide Security Integration Audit Milestone

## Audit findings

### Database access paths

- The app constructs one shared `ProfileDatabaseSessionController` and injects it through `ProfileAccessScope`.
- The only production UI call sites that open a profile database are `ProfilesScreen` profile switching and profile creation/adoption.
- Profile switching uses `switchProfile`, which closes existing profile handles before opening another profile.
- `ProfileDatabaseSessionController.openProfile` verifies the master credential, unwraps a profile-bound envelope, checks the lifecycle generation, opens the SQLCipher database, and checks handle ownership.
- Finance screens obtain the active handle from the session controller. The dashboard, transaction entry, accounts, categories, transaction history, and budgets screens explicitly check for an active profile/handle before loading. Their action handlers report errors if no active profile is available.

### Lock and lifecycle behavior

- `AppSessionManager` is wired to `ProfileDatabaseSessionController.closeAll` as its lock cleanup callback.
- Background, inactive, detached, and inactivity lock events close the active database session.
- `closeAll` invalidates in-flight opens, closes registered handles, and asks the SQLCipher factory to wait for in-flight opens and mutations.
- Unlocking the app with biometrics authenticates the device user only. It does not restore the master password or reopen a profile database. The user must select a profile and enter the master password again.
- The lock screen now explains this distinction.
- The root app widget now also initiates database-session cleanup when disposed, rather than relying only on lifecycle lock notifications.

### Password rotation and profile switching

- The profile selection and creation UI calls pending password-rotation recovery before proceeding.
- The database session controller enforces master-password verification and profile-key-envelope decryption for normal profile opens.
- The provisioner-created database handle is adopted into the same session controller.
- The audit found no other production UI call sites that directly open a profile database outside the profile screen.

## Changes in this milestone

1. Close all profile database handles when the root app widget is disposed.
2. Explain on the lock screen that biometric app unlock does not reopen the encrypted profile database.
3. Add a regression test that confirms app unlock fails closed when database cleanup reports an error.

## Remaining limitations

- `ProfileAccessScope` is an inherited dependency container, not a notifier for active-profile changes. Finance screens refresh on their own lifecycle/refresh paths; this milestone does not add reactive cross-screen profile-state notifications.
- A close failure is surfaced as an unlock failure, but physical-device validation is still needed to determine how each SQLCipher/native platform responds to close errors.
- A Dart-side `unawaited(closeAll())` during widget disposal initiates cleanup but cannot guarantee the operating system waits for asynchronous teardown to finish during abrupt process termination.
- Android and iOS lifecycle, biometric, Keystore/Keychain, and SQLCipher integration tests remain required.
- Flutter tests, Dart analyzer, and formatter must be run in an environment with the Flutter/Dart SDK.

## Validation

The package is checked for ZIP integrity and source-level integration points. No Flutter test execution or real-device test is claimed for this environment.
