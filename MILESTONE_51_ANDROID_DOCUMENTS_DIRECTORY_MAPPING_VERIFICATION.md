# Milestone 51: Android Documents Directory Mapping Verification

## Goal

Determine whether the canonical receipt resolver's `getApplicationDocumentsDirectory()` maps to Android `Context.filesDir`, so a future native dual-root inspector can open the canonical receipts tree from a trusted Context-derived root.

## Source facts verified

1. `lib/core/backup/restore_compensation_canonical_profile_path_resolver.dart` defaults its documents provider to `getApplicationDocumentsDirectory`.
2. The canonical receipt directory is built as:
   `getApplicationDocumentsDirectory()/private_receipts/<profile UUIDv4>`.
3. `MainActivity.stagingDirectory()` derives the staging directory from `noBackupFilesDir/restore_staging`.
4. Android `MainActivity` is a `FlutterActivity`; however, the checked-in Android source does not establish which exact Android directory the installed `path_provider_android` implementation returns for `getApplicationDocumentsDirectory()`.

## Why mapping cannot be certified in this workspace

- `pubspec.yaml` declares `path_provider: ^2.1.5`, but the cumulative project archive does not include `pubspec.lock`.
- No resolved `path_provider_android` version or package source is available in the project tree.
- Flutter SDK and Gradle execution are unavailable in this workspace.
- No Android emulator or physical device is available to compare the runtime Dart documents path with `Context.filesDir`.

A declared federated plugin constraint is not sufficient evidence of the exact Android implementation selected by dependency resolution. Therefore this milestone does not claim that `getApplicationDocumentsDirectory()` equals `filesDir`.

## Safe integration decision

No native documents-root adapter or JNI entry point was added. The existing native staging-root probe remains private and unregistered. The Dart backend remains `notIntegrated`.

A future runtime parity check must:
1. Resolve the Dart documents path using the same provider used by the canonical profile resolver.
2. Obtain the Android documents candidate from `Context` inside native Android code, not from a Dart-supplied absolute path.
3. Compare the two canonical directory identities using no-follow directory descriptors, not string equality alone.
4. Confirm the profile receipts child exists and is a real directory using descriptor-relative traversal.
5. Keep the result read-only and fail closed on missing, linked, special, or changed entries.

If the provider does not map to `filesDir`, the implementation must use the provider's verified Android mapping or a narrowly scoped trusted native resolver. It must not silently substitute `filesDir`.

## Verification status

Source inspection and contract checks only. No Flutter dependency resolution, Dart test/analyzer, Android Gradle build, NDK/JNI build, emulator test, or physical-device test was run.

No filesystem mutation, rename, journal append, retry, cleanup, or deletion is enabled.
