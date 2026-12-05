# Milestone 45: Android Native Build Preflight and Integration Status

## Result

The Milestone 44 JNI prototype and CMake build wiring are present in the source tree. A read-only preflight utility was added at:

`tools/verify_android_native_build_environment.py`

The utility checks whether the environment has the Flutter SDK, Android SDK, Gradle, CMake, NDK configuration, and the expected source/build integration files. It explicitly states that it is not a compiler or runtime test.

## Preflight executed in this environment

Result: **5/10 checks satisfied; build blocked**.

Satisfied:
- CMake executable is available.
- App Gradle file contains external CMake build wiring.
- CMake project file exists and names the JNI source.
- JNI C++ source exists and contains `openat`/`fstatat`.
- Kotlin native declaration exists.

Blocked:
- `ANDROID_SDK_ROOT` and `ANDROID_HOME` are unset.
- Flutter executable is not available in PATH.
- Gradle executable is not available in PATH.
- NDK environment variables are unset and no Android SDK installation is available for Gradle to resolve the Flutter-selected NDK.
- `android/local.properties` is absent, so the Flutter SDK path and effective Flutter defaults cannot be resolved.

The preflight exited with code 2, correctly indicating that the build environment is incomplete.

## Integration status

- CMake source and Gradle configuration are present.
- Kotlin has a private JNI declaration and wrapper.
- The wrapper is not registered with the Flutter MethodChannel.
- The native library is not loaded during normal app startup.
- The Dart capability gate remains `notIntegrated`.
- No production restore flow invokes this native prototype.

## Required verification on a configured Android workstation/CI

1. Install the Flutter SDK version used by the project and run `flutter doctor -v`.
2. Configure `android/local.properties` with the actual Flutter SDK path.
3. Install Android SDK platform 35, compatible Build Tools, CMake 3.22.1, and the exact NDK revision selected by `flutter.ndkVersion`.
4. Run `flutter pub get`.
5. Run `flutter test` and `dart analyze`.
6. Run `flutter build apk --debug -v` and confirm the shared library is packaged for each supported ABI.
7. Install on an emulator and physical device, then add a test-only JNI invocation harness before exposing the operation to application code.
8. Verify symlink rejection, missing child behavior, non-directory rejection, replacement races, descriptor closure, and process termination behavior.
9. Only after all platform tests pass should the Dart capability gate be changed.

## Verification boundary

- The preflight script was executed and reported 5/10 checks satisfied.
- Python syntax compilation of the preflight script and static source checks were performed during packaging.
- No Gradle, Flutter, Android SDK/NDK, CMake Android toolchain, JNI compilation, APK packaging, emulator, or physical-device test could be run here.
- Consequently, compilation and runtime correctness remain unverified.
- No receipts installation, directory promotion, journal append, mutation, automatic retry, or deletion capability is enabled.
