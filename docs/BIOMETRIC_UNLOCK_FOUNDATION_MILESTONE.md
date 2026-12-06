# Biometric Unlock Foundation

## Included

- `local_auth` dependency for Android/iOS platform authentication.
- `BiometricAuthService` checks device support, biometric enrollment, and available methods.
- Typed outcomes distinguish success, unavailable hardware, missing enrollment, cancellation, and failure.
- `UnlockCoordinator` routes success to the unlocked decision and every non-success result to a separate fallback flow.
- Unit-test source uses a fake platform adapter for deterministic capability and decision tests.

## Security boundary

This milestone does **not** encrypt or decrypt the SQLCipher database key, configure authentication-bound Android Keystore/iOS Keychain items, implement a master password, or connect the coordinator to the app router. A biometric success result alone must never be treated as proof that a database key has been securely released. The current profile-key storage integration remains unchanged.

## Native runner setup still required

This source tree does not currently contain generated Android/iOS runner projects. When runners are generated:

- Android: configure the activity as `FlutterFragmentActivity` as required by `local_auth`, add the `USE_BIOMETRIC` permission to the app manifest, and verify the app theme and minimum SDK against the plugin's current installation guide.
- iOS: add `NSFaceIDUsageDescription` to `Info.plist`; verify the deployment target and device behavior.
- Test fingerprint, face authentication, device passcode fallback policy, lockout, cancellation, background/foreground transitions, and devices without biometrics on physical devices.

## Verification status

The source archive can be inspected, but Flutter/Dart SDK is not available in this environment. `flutter pub get`, `dart format`, `flutter analyze`, unit tests, Android build, and iOS build have not been run. Do not treat this milestone as compiled or production-ready.
