# Milestone 55: Flutter-Only Parity Probe and Kotlin Bridge Retirement

## User technology policy

The project is Flutter/Dart first. Do not add Kotlin implementation for new
features. If Flutter cannot safely provide a capability, document the limitation
and evaluate Python only where Python can genuinely run in the target app
environment. Do not pretend Python can replace Android filesystem primitives.

## Changes in this milestone

- Removed the Dart parity probe's `MethodChannel` dependency.
- The Dart probe now validates that the candidate path is absolute and then
  returns `unavailable`.
- The verifier continues to fail closed. `mayExecuteDirectoryTransaction`
  remains permanently false.
- Updated probe tests to assert the Flutter-only, no-native-call behavior.
- No new Kotlin, Java, JNI, or Python implementation was added.

## Why the parity check is unavailable

`path_provider` gives Dart a path string. It does not expose a portable,
race-resistant directory object identity check (for example, comparing
filesystem device and inode values for already-open directory descriptors).
A path-string comparison is not an equivalent security guarantee.

Python does not solve this limitation merely by being Python. A Python runtime
inside the Flutter Android app would still need supported access to the same
Android filesystem APIs and security guarantees. Adding Python solely to call
native filesystem primitives would add complexity without removing the native
dependency.

## Existing Kotlin code is not yet deleted

The cumulative project still contains `MainActivity.kt` and earlier Android
native implementations for other existing capabilities, including durable
journaling, profile transaction locks, staging, and synchronization. Deleting
that file now would remove existing platform-channel handlers and break those
capabilities. This milestone removes the Dart dependency on the Kotlin parity
handler only. It does not claim that all historical Kotlin has been migrated.

Those remaining operations need an operation-by-operation Flutter-first
migration plan and equivalent safety tests before their old implementations can
be retired. No restore directory transaction is enabled by this milestone.

## Verification

- Source-level checks: confirm the parity probe contains no `MethodChannel`,
  `flutter/services.dart`, or platform invocation.
- Flutter unit tests were updated but not executed because Flutter/Dart SDKs
 are unavailable in this environment.
- Android/Kotlin/NDK builds and device tests were not run.
- Existing native host tests are unchanged and do not establish Flutter runtime
  behavior.
