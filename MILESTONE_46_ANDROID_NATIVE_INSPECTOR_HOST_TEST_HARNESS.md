# Milestone 46: Android Native Inspector Core Host Test Harness

## Changes

The descriptor-relative inspection logic was extracted into a shared, JNI-independent C++17 header:

`android/app/src/main/cpp/restore_fs_inspector_core.h`

The Android JNI translation unit now delegates child inspection to this shared core. A host test harness compiles and exercises the exact same core code:

- `tools/native_inspector_host_tests/restore_fs_inspector_core_test.cpp`
- `tools/native_inspector_host_tests/run_host_tests.sh`

The harness creates a temporary directory tree and verifies safe component validation, successful directory identity matching, missing child rejection, symlink no-follow rejection, regular-file rejection, and traversal-name rejection.

## Tests actually run

The host harness was compiled with strict warnings (`-Wall -Wextra -Werror`) and run successfully using both available host compilers:

- `g++`: 6/6 assertions passed.
- `clang++`: 6/6 assertions passed.

This validates the shared POSIX core on the current Linux host only. It is not an Android ABI build, Android Bionic compatibility check, JNI link/load test, or Android device test.

## Android build status

Still blocked. This environment has no Android SDK, no `ANDROID_SDK_ROOT`/`ANDROID_HOME`, no Flutter executable, no Gradle executable, no NDK environment, and no `android/local.properties`. CMake is installed on the host, but the Android toolchain file and NDK are not.

The read-only preflight utility remains available at `tools/verify_android_native_build_environment.py`. Its previous result was 5/10 checks satisfied and exit code 2.

## Scope and safety

- JNI wrapper remains private and is not registered on the Flutter MethodChannel.
- Dart backend capability remains `notIntegrated`.
- No production restore flow calls the inspector.
- No canonical receipts root inspection or two-root filesystem comparison is implemented.
- No directory promotion, journal append, mutation, retry, or deletion capability is enabled.
- The host harness does not prove Android runtime behavior, cross-process race resistance, or power-loss safety.

## Remaining verification

A configured Android workstation or CI runner must still run Flutter tests/analyzer, Gradle/CMake Android build, verify the packaged `.so` for supported ABIs, load the JNI method on an emulator and physical devices, and test the Android-specific filesystem behavior before the capability can be enabled.
