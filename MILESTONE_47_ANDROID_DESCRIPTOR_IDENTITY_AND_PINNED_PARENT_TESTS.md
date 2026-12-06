# Milestone 47: Android Descriptor Identity and Pinned-Parent Tests

## Changes

The shared native inspector core now records the parent descriptor identity before and after child inspection. It requires the parent device/inode identity to remain equal, and requires the child descriptor identity to match the no-follow `fstatat` result obtained relative to that same pinned parent descriptor.

The JNI result array was extended from 10 to 12 values to include the parent descriptor's post-inspection device and inode. The JNI method remains private and is not registered on the Flutter MethodChannel.

## Additional host test

The native host harness now renames the original root directory after opening its descriptor, creates a replacement directory at the original path, and then inspects the child using the already-open descriptor. The test confirms that inspection still resolves to the original pinned directory rather than the replacement at the old path.

It also verifies that the parent descriptor identity reported before and after inspection is unchanged.

## Tests actually run

The shared POSIX core was compiled with `-std=c++17 -Wall -Wextra -Werror -O2` and executed with both host compilers:

- `g++`: 8/8 checks passed.
- `clang++`: 8/8 checks passed.

Checks cover safe component validation, valid directory identity, missing child rejection, symlink no-follow rejection, regular-file rejection, traversal-name rejection, pinned parent behavior after path replacement, and parent descriptor identity revalidation.

## Important limits

- These are Linux host tests against the shared POSIX core, not Android Bionic/NDK tests.
- The JNI translation unit has not been compiled or loaded.
- The root path is still opened by the private Kotlin wrapper using a trusted app-private path. Its ancestor components are not individually traversed from a pre-pinned higher-level descriptor.
- Only one child component is inspected.
- This does not inspect the canonical profile receipts directory or compare two transaction directories/filesystems.
- It does not prove resistance to all concurrent namespace races or process/power failure.
- JNI remains private; Dart capability remains `notIntegrated`.
- No production restore, directory promotion, journal append, mutation, retry, or deletion capability is enabled.

## Verification environment

The Android build remains blocked because Android SDK, NDK, Flutter SDK, Gradle executable, and `android/local.properties` are not available in this environment. No Android build or device test is claimed.
