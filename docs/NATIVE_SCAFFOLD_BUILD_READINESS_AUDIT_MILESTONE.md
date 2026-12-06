# Native Scaffold Build Readiness Audit Milestone

## Purpose

This milestone adds a read-only audit for the Flutter Android and iOS native
scaffolds. It does not fabricate Xcode project files, Gradle wrapper binaries,
or machine-specific SDK paths. It does not modify existing native files.

## Development application identity

Both platform configurations are intended to use:

`com.hirenmodi1008.mymoneymanager`

## Audit tool

Run from the repository root:

```bash
python3 tooling/native_scaffold_audit.py
python3 tooling/native_scaffold_audit.py --json
```

The audit checks:

- Android Gradle settings, app module, manifest, Kotlin entry point, wrapper
  scripts and wrapper JAR.
- iOS Podfile, Xcode project/workspace, Flutter framework metadata, Runner
  delegate, plist, storyboards and app icon catalog.
- Android application ID, notification permissions and plugin receivers.
- iOS notification delegate, Flutter plugin registration and Xcode bundle ID.

Exit code is `0` only when all required files and static checks pass. The audit
is read-only and intentionally reports missing files rather than generating
or overwriting them.

## Current source snapshot findings

The Android module contains its Gradle Kotlin DSL files, manifest and Kotlin
entry point, but lacks the Gradle wrapper scripts and wrapper JAR required for
a normal wrapper-based build.

The iOS snapshot contains `AppDelegate.swift` and `Info.plist`, but does not
contain the Podfile, Runner Xcode project/workspace, Flutter metadata,
storyboards or asset catalog. Therefore a complete iOS build cannot be
performed from this snapshot alone.

The selected iOS bundle ID is documented and used as the intended value, but
cannot be verified in an Xcode project until that project exists.

## Safe completion sequence on a machine with Flutter installed

1. Make a separate backup of the project before generating native scaffolding.
2. Install a Flutter SDK meeting the project's `pubspec.yaml` constraints.
3. Generate/merge Android and iOS scaffolding using the Flutter CLI, reviewing
   every changed native file rather than blindly overwriting custom files.
4. Set the Android `applicationId` and iOS Runner `PRODUCT_BUNDLE_IDENTIFIER`
   to `com.hirenmodi1008.mymoneymanager`.
5. Confirm notification plugin manifest entries and iOS plugin registration
   survive the scaffold merge.
6. Run `flutter pub get`, `flutter analyze`, `flutter test`, and an Android
   debug build. Run the iOS simulator/device build on macOS with Xcode and CocoaPods.
7. Test actual permission prompts, scheduled delivery, reboot restoration on
   Android, and delivery/foreground presentation on a physical iPhone.

## Validation boundaries

- Python source tests and static configuration audit can run without Flutter.
- Flutter analyzer, Flutter tests, Gradle build, Xcode build, and physical-device
  notification delivery are not claimed by this milestone.
- Do not publish until store identifier ownership/availability and release
  signing are checked.
