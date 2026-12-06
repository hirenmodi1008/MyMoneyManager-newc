# Milestone 52: Android Runtime Documents-Directory Parity Probe

## Implementation

Added a private Kotlin parity probe in `MainActivity` and a private JNI function in the existing native library.

The Kotlin boundary:
- accepts the candidate path returned by Dart's `getApplicationDocumentsDirectory()`;
- rejects blank and non-absolute candidates;
- derives the trusted Android comparison root from `Context.filesDir`;
- requires the candidate's canonical path to equal the trusted Context directory's canonical path;
- uses `Os.lstat` to reject a final symlink or non-directory entry;
- calls the native read-only identity comparison.

The JNI boundary:
- opens both paths with `O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC`;
- obtains directory identities with `fstat`;
- rechecks both opened descriptors before returning;
- compares `(st_dev, st_ino)` to determine whether both descriptors refer to the same directory object;
- closes both descriptors on success and failure paths.

The native result is an eight-element array: status, errno, trusted device/inode, candidate device/inode, same-object flag, and comparison-available flag.

## Important scope boundary

This is a private Android-side probe only. It is not registered on Flutter MethodChannel, and no Dart caller invokes it yet. The Dart capability remains `notIntegrated`.

The probe does not establish that `path_provider_android` currently returns `filesDir` on a real device. That requires resolving the actual plugin dependency and running the probe on supported Android configurations. A mismatch fails closed.

No directory creation, rename, replacement, journal append, retry, cleanup, or deletion is performed or enabled.

## Host verification

The shared POSIX descriptor-identity comparison helper was exercised with both host compilers:

- `g++`: 14/14 checks passed.
- `clang++`: 14/14 checks passed.

The tests cover matching descriptors for the same directory object, distinct directory objects on the same filesystem, and the existing traversal, symlink, identity-revalidation, and same/different filesystem cases.

These tests do not compile or load the JNI translation unit.

## Not verified

No Android SDK/NDK, Flutter SDK, Gradle executable, resolved `pubspec.lock`, emulator, or physical device was available. Therefore:
- Android CMake/NDK compilation was not run;
- JNI symbol resolution/loading was not tested;
- Kotlin compilation was not run;
- the private probe was not executed on Android;
- Dart tests/analyzer were not run.

The native path-open code uses `O_NOFOLLOW` on the final path component. Kotlin additionally checks canonical-path equality and lstat of the candidate's final component. This does not claim complete race immunity for all ancestors of the path. It is a read-only parity probe, not authorization for later filesystem mutation.
