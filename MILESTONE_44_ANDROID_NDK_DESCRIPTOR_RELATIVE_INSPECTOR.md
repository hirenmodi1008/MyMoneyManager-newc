# Milestone 44: Android NDK/JNI Descriptor-Relative Read-Only Inspector

## What was added

- Android CMake project at `android/app/src/main/cpp/CMakeLists.txt`.
- C++17 JNI shared library source at `android/app/src/main/cpp/restore_fs_inspector.cpp`.
- Android app Gradle externalNativeBuild configuration using CMake 3.22.1.
- Private Kotlin wrapper in `MainActivity` for one generated child directory beneath the trusted restore staging root.
- Native inspection uses:
  - `open()` with `O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC` for the trusted staging root.
  - `fstat()` on the root descriptor.
  - `openat()` with `O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC` for one generated child component.
  - `fstat()` on the opened child descriptor.
  - `fstatat(..., AT_SYMLINK_NOFOLLOW)` on the child name relative to the pinned root descriptor.
  - Device/inode/type comparison between the opened child descriptor and the parent-relative entry lookup.
  - Explicit descriptor close paths on success and errors.

## Deliberate scope limits

This is a narrow native primitive prototype, not the complete Milestone 42 inspector.

- It inspects one generated child directly under the app-private `restore_staging` root.
- It does not inspect the canonical profile receipts root.
- It does not traverse multiple nested path components.
- The staging root itself is opened by its trusted absolute path with `O_NOFOLLOW` on the final component. Its ancestor components are not individually opened relative to a pinned descriptor.
- It does not compare canonical receipts and selected receipts parent filesystem identities.
- It does not return the complete Milestone 42 evidence report.
- It is not registered on the Flutter MethodChannel and is not called by production restore flow.
- The Dart backend capability remains not integrated. No path-based fallback is enabled.
- No mutation, directory rename, journal append, retry, or deletion capability is added.

The JNI method is private to `MainActivity`. Its root path is supplied from the activity's own `stagingDirectory()` helper, not from Dart or a MethodChannel argument. The child name is restricted to a single ASCII component.

## Build compatibility

The project uses AGP 8.6.0, Kotlin 2.0.20, and compileSdk 35. The app inherits `ndkVersion` and `minSdk` from Flutter. The ZIP does not include `android/local.properties`, so the effective Flutter SDK version, minSdk value, and selected NDK revision cannot be resolved from the archive alone.

The Gradle configuration now requests CMake 3.22.1. A local Android SDK/NDK installation must provide compatible CMake and NDK packages. Build integration is source-added but not compiled or validated in this environment.

## Safety and verification boundary

- The native inspector is read-only.
- It rejects empty, dot, dot-dot, slash-containing, backslash-containing, and non-ASCII-safe child names.
- It opens the child relative to the pinned root descriptor with no-follow directory semantics.
- It compares the opened child's device/inode with `fstatat` evidence.
- It does not claim full ancestor-path race resistance or complete two-root transaction safety.
- It is intentionally not exposed to Dart until native build and device verification are complete.

Source checks and ZIP integrity checks are performed when packaging. No Dart/Flutter tests, Gradle build, CMake build, NDK compilation, JNI load test, emulator test, or physical Android device test was run. No concurrency, symlink-race, process-death, crash-injection, or power-loss test was run.
