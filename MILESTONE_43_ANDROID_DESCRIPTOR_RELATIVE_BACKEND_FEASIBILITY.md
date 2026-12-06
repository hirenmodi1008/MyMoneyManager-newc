# Milestone 43: Android Descriptor-Relative Backend Feasibility

## Decision

**Do not implement this primitive through `android.system.Os`. Use a dedicated JNI/NDK backend if the project proceeds.**

The official Android `android.system.Os` API reference documents path-oriented `open(String, ...)`, `lstat(String)`, and descriptor-based `fstat(FileDescriptor)`. The published method reference does not list `openat` or `fstatat`. Therefore, the current Kotlin bridge cannot safely implement the Milestone 42 contract using only the public `Os` wrapper methods.

Reference: https://developer.android.com/reference/android/system/Os

## Project inspection

Observed in the Milestone 42 source archive:

- Android Gradle Plugin: 8.6.0.
- Kotlin Gradle plugin: 2.0.20.
- `compileSdk`: 35.
- `minSdk`: inherited from `flutter.minSdkVersion`; no literal minimum is set in the app Gradle file.
- NDK version: inherited from `flutter.ndkVersion`.
- No `CMakeLists.txt` exists in the Android project.
- No project-owned `.c` or `.cpp` source files exist.
- `android/local.properties` is absent in the archive, so the local Flutter SDK path and effective Flutter defaults cannot be resolved from this source package.
- Existing `MainActivity.kt` uses path-based `File`, `canonicalFile`, `Os.lstat(path)`, and `Os.open(path, ...)` operations. No `openat` or `fstatat` call exists.

The public API reference lists `Os` as available from API 21, but that does not establish availability of the required descriptor-relative wrappers. `compileSdk 35` also does not make a missing public method available.

## Recommended native architecture

If implementation is approved in a later milestone:

1. Add a small Android NDK shared library, integrated with the app's existing Gradle/Flutter build using CMake or ndk-build.
2. Implement JNI methods around libc `openat`, `fstatat`, `fstat`, and `close`.
3. Resolve roots inside native code from trusted app-private directories. Do not accept arbitrary absolute paths from Dart.
4. Traverse each component relative to a pinned parent descriptor, using `O_DIRECTORY | O_NOFOLLOW` and `AT_SYMLINK_NOFOLLOW` where applicable.
5. Use `fstat` on each opened descriptor and compare device/inode identity before and after traversal.
6. Check `st_dev` for both parent directories and fail closed if identities are unavailable or differ.
7. Define and test minimum supported API behavior. A missing library, missing symbol, unsupported syscall, or unsupported filesystem must return unavailable, never fall back to path-based mutation.
8. Keep the native operation read-only. Directory rename/promotion must remain a separate future capability with its own transaction and crash-safety review.

## Why no JNI implementation is added in this milestone

The archive does not contain CMake/NDK integration, a resolved Flutter SDK path, or a declared literal minSdk. Adding native build integration without those facts would require guessing build configuration and compatibility. A partial JNI shim without verified packaging and device coverage would create a misleading capability.

This milestone therefore adds a fail-closed Dart backend capability gate. Its default is `notIntegrated`; path-based fallback and filesystem mutation remain disabled. Tests describe the intended gate behavior but have not been executed because Flutter/Dart tooling is unavailable.

## Verification boundary

- Reviewed the project Gradle configuration, Android manifest, Kotlin bridge, and native source inventory.
- Cross-checked the public `android.system.Os` API reference.
- Added a Dart capability gate and focused unit tests.
- No Android SDK/NDK build, JNI compilation, Flutter test, analyzer, formatter, emulator test, or physical-device test was run.
- No descriptor-relative filesystem operation was implemented or claimed.
