# Milestone 49: Android Dual-Root Filesystem Comparison Core

## Changes

Added `DualRootInspectionResult` and `InspectAndCompareDirectoryParents` to the shared native C++ core.

The API accepts two independently opened, trusted root directory descriptors and two relative component paths. It:

1. Runs the existing no-follow, descriptor-relative inspection on the first directory parent.
2. Runs the same inspection on the second directory parent.
3. Fails closed if either traversal fails.
4. Compares the terminal inspected directory `st_dev` values.
5. Reports whether the two inspected directories reside on the same filesystem.

The caller must supply the actual source and destination parent directories for a future directory rename. Comparing arbitrary leaves or unrelated directories would not establish the filesystem relationship needed by a particular rename operation.

## Host tests

The shared core was compiled and executed with both available compilers using C++17 and strict warnings:

- `g++`: 11/11 checks passed.
- `clang++`: 11/11 checks passed.

The harness verifies same-filesystem comparison using two directory parents on the host filesystem. It also conditionally exercises a separate `/dev/shm` mount if the environment exposes one with a different `st_dev`, and checks that an invalid second path fails closed.

The current host exposes `/dev/shm` on a different device ID from the temporary project filesystem. The harness created and removed a temporary directory under that mount and exercised the cross-filesystem negative case. The positive same-filesystem case and invalid-path fail-closed case were also exercised.

## Integration boundary

This milestone adds the shared native core API and host coverage only.

- No JNI dual-root entry point has been exposed.
- No Kotlin wrapper has been added because the project source does not currently define a verified canonical profile receipts directory resolver. Guessing that path would be unsafe.
- Existing one-root JNI prototype remains private and is not registered with Flutter MethodChannel.
- Dart capability remains `notIntegrated`.
- No receipts directory promotion, rename, mutation, journal append, retry, or deletion capability is enabled.

## Safety limits

Matching `st_dev` is a necessary same-filesystem check for a future rename between the inspected directories, but it is not sufficient to authorize a directory transaction. A future implementation must additionally bind the descriptors to the intended canonical profile and staging roots, validate transaction/profile identity, establish destination absence/no-replace semantics, preserve directory durability requirements, and use a journaled recovery protocol.

The descriptor traversal narrows namespace race windows but does not prove immunity to all concurrent namespace mutation.

## Android verification

Android SDK, NDK, Flutter, Gradle and local.properties remain unavailable. No Android NDK build, JNI compile/load, emulator test, or physical-device test was run. The host tests exercise the shared POSIX core only and do not establish Android Bionic compatibility.
