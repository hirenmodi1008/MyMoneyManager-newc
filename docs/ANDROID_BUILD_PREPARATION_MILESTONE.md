# Android Build Preparation Milestone

## Added
- `tooling/android_build_preflight.py`: read-only Android-specific check for application ID, Gradle wrapper, MainActivity package, notification permissions/receivers, desugaring, Flutter, Java, Android SDK and adb.
- `tooling/run_android_validation.sh`: ordered local validation workflow: preflight, `flutter doctor -v`, `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build apk --debug`.
- Python tests for missing toolchain, complete mocked Android configuration, and report counts.

## Run after installing Flutter and Android SDK
From project root:

```bash
python3 tooling/android_build_preflight.py
bash tooling/run_android_validation.sh
```

The validation script stops at the first failed command. It does not install SDKs or modify Gradle files.

## Environment limitation for this milestone
This execution environment has Java 21 but no Flutter, Dart, Android SDK, adb, or Gradle executable. The Android Gradle wrapper scripts/JAR are still absent, so a Gradle build cannot be run here. iOS still requires macOS/Xcode and is outside this Android-focused milestone.

Passing Python tests validates the diagnostic scripts only, not the Flutter app build or actual notifications.
