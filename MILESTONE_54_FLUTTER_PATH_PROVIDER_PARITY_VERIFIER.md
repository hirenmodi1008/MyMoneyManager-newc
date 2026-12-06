# Milestone 54: Flutter Path Provider Parity Verifier

## Added

Added `RestoreCompensationAndroidDocumentsDirectoryParityVerifier`.

The verifier:
1. Checks the runtime platform and returns `notAndroid` without calling Android APIs on other platforms.
2. Resolves the candidate using the same `getApplicationDocumentsDirectory()` provider used by the canonical profile path resolver.
3. Sends only that resolved candidate path to the existing controlled Android parity probe.
4. Reports one of `verified`, `mismatch`, or `unavailable` (plus `notAndroid`).
5. Fails closed if path-provider resolution throws, the candidate is not absolute, or the native probe is unavailable or incomplete.

The trusted comparison root remains selected inside Android `MainActivity` from `Context.filesDir`. Dart cannot supply or override that trusted root.

Added injectable provider/platform/probe seams and Flutter unit tests for non-Android behavior, successful identity parity, identity mismatch, provider failure, and native bridge unavailability.

## Capability boundary

A verified parity result is evidence only. `mayExecuteDirectoryTransaction` is permanently false in this verifier. The Android descriptor-relative backend remains `notIntegrated`; no receipts directory operation, rename, journal append, retry, cleanup, or deletion is enabled.

## Verification status

The Flutter tests were authored but not executed because Flutter/Dart SDKs are unavailable. Android Gradle/Kotlin/NDK compilation, JNI loading, and emulator/physical-device runtime verification were not performed. The actual path-provider-to-`filesDir` mapping therefore remains unverified until the app is run on Android.

The cumulative native POSIX host test suite was rerun with both `g++` and `clang++`; 14/14 checks passed for each compiler. Those tests do not exercise Flutter, Kotlin, JNI, or Android Bionic.
