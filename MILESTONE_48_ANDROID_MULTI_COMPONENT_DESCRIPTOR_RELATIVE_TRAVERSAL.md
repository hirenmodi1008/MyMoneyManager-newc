# Milestone 48: Android Multi-Component Descriptor-Relative Traversal

## Changes

The shared native core now supports a bounded relative path of up to 32 generated components. It no longer limits inspection to one direct child.

For every component, the core:

1. Validates that the name is one safe ASCII component (letters, digits, underscore, hyphen; no separators, `.` or `..`).
2. Captures the current parent descriptor identity with `fstat`.
3. Opens the next directory relative to that pinned parent using `openat` with `O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC`.
4. Captures the opened child identity with `fstat`.
5. Looks up the name relative to the same parent with `fstatat(..., AT_SYMLINK_NOFOLLOW)`.
6. Requires the opened child and no-follow named entry to have matching device and inode identity.
7. Retains every opened directory descriptor until the full traversal has completed.
8. Revalidates each pinned parent descriptor, child descriptor, and named edge while all descriptors remain open.
9. Revalidates the root descriptor identity before returning.

The JNI entry point now accepts an array of generated path components and returns a variable-length evidence array. The private Kotlin wrapper validates component count and each component before invoking JNI.

## Tests actually run

The host test harness was updated to cover a three-component nested directory path and ran successfully with both compilers using `-std=c++17 -Wall -Wextra -Werror -O2`.

- `g++`: 9/9 checks passed.
- `clang++`: 9/9 checks passed.

Coverage:
- Safe component validation.
- Three-component traversal.
- Child identity matching and parent descriptor identity revalidation at every level.
- Missing nested child rejection.
- Symlink rejection at the first component.
- Symlink rejection at an intermediate component.
- Regular-file rejection.
- Traversal, empty path, and excessive depth rejection.
- Pinned root behavior after the original root path is renamed and replaced.

## Boundaries

- The test harness executes the shared POSIX core on the current Linux host. It does not prove Android Bionic/NDK compatibility.
- The JNI translation unit and Kotlin external declaration have not been compiled or loaded on Android.
- The root path is still opened from a trusted Context-derived private staging path. Ancestors of that root are not individually traversed from a higher pinned descriptor.
- This inspector handles only directory traversal under one root. It does not yet inspect both canonical receipts and selected staging roots or compare their filesystem identities.
- Revalidation narrows race windows but does not prove immunity to all concurrent namespace mutation.
- No filesystem mutation, rename, journal append, retry, or deletion capability is enabled.
- JNI remains private and the Dart capability remains `notIntegrated`.

## Android verification status

Android SDK, NDK, Flutter SDK, Gradle, and `android/local.properties` remain unavailable in this environment. No Android build, ABI packaging, JNI load, emulator, or physical-device test was run.
