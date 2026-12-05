# App-wide Lock & Session Manager

## Added
- Root-level app session gate.
- App starts locked.
- Master password verification through the existing credential service.
- Biometric prompt through the existing local-auth abstraction.
- Immediate lock on app lifecycle background/inactive/detached states.
- Two-minute inactivity timeout, refreshed by pointer activity.
- Manual session lock API for future Settings integration.
- Reduced UI access while locked by replacing the app content with the lock screen.

## Important security boundary
- Biometric success currently unlocks the app UI session only. It does not decrypt,
  retrieve, or release SQLCipher database keys.
- Master password verification currently verifies the configured password only.
  Database key envelope unlock remains a separate operation and is not wired into
  this session gate.
- App lifecycle callbacks and inactivity timers are best-effort UI controls, not
  protection against a compromised/rooted device, OS-level capture, or memory
  inspection.
- This milestone does not claim full application cryptographic lock.

## Configuration
- The inactivity timeout is currently two minutes in `lib/app/app.dart`.
- `lockOnBackground` is enabled.
- A Settings screen can later expose the timeout and biometric preference.

## Validation
- ZIP integrity checked.
- Flutter SDK unavailable in this environment. `flutter analyze`, unit/widget tests,
  and Android/iOS device testing have not been run.
